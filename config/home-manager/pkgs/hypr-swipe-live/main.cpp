// swipe-live: Hyprland's workspace swipe with two changes.
//  - The previewed workspace is live. Hyprland leaves its windows `suspended` until the swipe
//    commits, so clients such as kitty stop drawing and the preview is a still image.
//  - It wraps between the first and the last workspace of the monitor.
//
// It registers its own trackpad gesture (no function hooks). The swipe itself follows
// src/managers/input/UnifiedWorkspaceSwipeGesture.cpp of Hyprland v0.57.2 and reads the same
// gestures:workspace_swipe_* options, except create_new and use_r: it only visits workspaces
// that exist.
//
// Lua: hl.plugin.swipe_live.enable([fingers = 3]) -> true | false, error
// Call it on every config load: Hyprland drops all gestures on a reload.

#include <hyprland/src/plugins/PluginAPI.hpp>

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/config/ConfigValue.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/GlobalWindowController.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/layout/algorithm/Algorithm.hpp>
#include <hyprland/src/layout/space/Space.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/managers/input/UnifiedWorkspaceSwipeGesture.hpp>
#include <hyprland/src/managers/input/trackpad/TrackpadGestures.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/state/WorkspaceState.hpp>
#include <hyprland/src/state/workspace/Resolver.hpp>

#include <lua.hpp>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <optional>
#include <stdexcept>

static HANDLE           g_handle    = nullptr;
static int              g_instances = 0; // live gesture objects; must be 0 before dlclose
static size_t           g_fingers   = 0; // finger count of the registered gesture, 0 = none

constexpr const float   DELTA_SCALE = 1.F;

class CLiveSwipeGesture : public ITrackpadGesture {
  public:
    CLiveSwipeGesture() {
        g_instances++;
        m_timer = makeShared<CEventLoopTimer>(std::nullopt, [this](SP<CEventLoopTimer> self, void*) { tick(); }, nullptr);
        g_pEventLoopManager->addTimer(m_timer);
    }

    ~CLiveSwipeGesture() override {
        cancel();
        m_timer->cancel();
        g_pEventLoopManager->removeTimer(m_timer);
        g_instances--;
    }

    void begin(const STrackpadGestureBegin& e) override {
        cancel();
        ITrackpadGesture::begin(e);

        if (g_pSessionLockManager->isSessionLocked() || g_pUnifiedWorkspaceSwipe->isGestureInProgress())
            return;

        start(Desktop::focusState()->monitor());
    }

    void update(const STrackpadGestureUpdate& e) override {
        if (!m_origin)
            return;

        static auto PINVERT = CConfigValue<Config::INTEGER>("gestures:workspace_swipe_invert");

        // Always read the distance: it also tracks state for the next event.
        const double DELTA = distance(e);
        move(m_delta + (*PINVERT ? -DELTA : DELTA));
    }

    void end(const STrackpadGestureEnd& e) override {
        finish();
    }

    bool isDirectionSensitive() override {
        return true;
    }

  private:
    // What a workspace looked like before the swipe touched it.
    struct SBaseline {
        Vector2D offset;
        float    alpha  = 1.F;
        bool     forced = false;
    };

    static SBaseline acquire(const PHLWORKSPACE& ws) {
        const SBaseline BASE{.offset = ws->m_renderOffset->goal(), .alpha = ws->m_alpha->goal(), .forced = ws->m_forceRendering};
        ws->m_forceRendering = true;
        return BASE;
    }

    static int64_t swipeDistance() {
        static auto PDIST = CConfigValue<Config::INTEGER>("gestures:workspace_swipe_distance");
        return std::clamp<int64_t>(*PDIST, 1, UINT32_MAX);
    }

    // One full workspace step, along the axis the workspace animation uses.
    Vector2D step(const PHLMONITOR& monitor) const {
        static auto PGAP  = CConfigValue<Config::INTEGER>("general:gaps_workspaces");
        const auto  STYLE = m_origin->m_renderOffset->getStyle();
        if (STYLE == "slidevert" || STYLE.starts_with("slidefadevert"))
            return {0.0, monitor->m_size.y + *PGAP};
        return {monitor->m_size.x + *PGAP, 0.0};
    }

    bool validOrigin() const {
        const auto MONITOR = m_monitor.lock();
        return MONITOR && MONITOR->m_enabled && m_origin && m_origin->m_monitor == MONITOR && MONITOR->m_activeWorkspace == m_origin;
    }

    // The next existing workspace on the monitor. The resolver wraps at both ends.
    PHLWORKSPACE neighbourAt(int direction, const PHLMONITOR& monitor) const {
        const auto TARGET = State::Workspace::resolver()->getWorkspaceTargetFromString(direction < 0 ? "m-1" : "m+1", monitor);
        if (!TARGET.valid())
            return nullptr;
        const auto WORKSPACE = State::Workspace::state()->find(TARGET);
        return WORKSPACE == m_origin ? nullptr : WORKSPACE;
    }

    bool start(const PHLMONITOR& monitor) {
        if (!monitor || !monitor->m_enabled || !monitor->m_activeWorkspace)
            return false;

        m_monitor = monitor;
        m_origin  = monitor->m_activeWorkspace;
        if (!neighbourAt(1, monitor)) { // the only workspace here
            reset();
            return false;
        }

        m_originBase = acquire(m_origin);

        const auto VALIDATE = [this] {
            if (!validOrigin())
                cancel();
        };
        m_listeners.disconnect     = monitor->m_events.disconnect.listen([this] { cancel(); });
        m_listeners.destroy        = monitor->m_events.destroy.listen([this] { cancel(); });
        m_listeners.monitorChanged = m_origin->m_events.monitorChanged.listen(VALIDATE);
        m_listeners.activeChanged  = m_origin->m_events.activeChanged.listen(VALIDATE);

        // Bars are faded out behind a fullscreen window; show them while swiping.
        const auto FSWINDOW = Fullscreen::controller()->getFullscreenWindow(m_origin);
        if (FSWINDOW && Fullscreen::controller()->getFullscreenModes(FSWINDOW).internal == Fullscreen::FSMODE_FULLSCREEN) {
            for (const auto& ls : monitor->m_layerSurfaceLayers[2])
                *ls->alpha()[Desktop::View::LS_ALPHA_FADE] = 1.F;
        }
        return true;
    }

    void move(double delta) {
        static auto PDIRLOCK          = CConfigValue<Config::INTEGER>("gestures:workspace_swipe_direction_lock");
        static auto PDIRLOCKTHRESHOLD = CConfigValue<Config::INTEGER>("gestures:workspace_swipe_direction_lock_threshold");
        static auto PFOREVER          = CConfigValue<Config::INTEGER>("gestures:workspace_swipe_forever");

        if (!validOrigin()) {
            cancel();
            return;
        }

        const auto   MONITOR  = m_monitor.lock();
        const double DISTANCE = swipeDistance();

        m_avgSpeed = (m_avgSpeed * m_speedPoints + std::abs(m_delta - delta)) / (m_speedPoints + 1);
        m_speedPoints++;
        m_delta = std::clamp(delta, -DISTANCE, DISTANCE);

        if (*PDIRLOCK) {
            const int DIRECTION = m_delta < 0 ? -1 : 1;
            if (m_initialDirection != 0 && m_initialDirection != DIRECTION)
                m_delta = 0;
            else if (m_initialDirection == 0 && std::abs(m_delta) > *PDIRLOCKTHRESHOLD)
                m_initialDirection = DIRECTION;
        }

        const int  DIRECTION = m_delta < 0 ? -1 : 1;
        const auto STEP      = step(MONITOR);

        setNeighbour(neighbourAt(DIRECTION, MONITOR));
        if (!m_neighbour) // the other workspaces went away mid-swipe
            m_delta = 0;

        const Vector2D OFFSET = STEP * (-m_delta / DISTANCE);
        m_origin->m_renderOffset->setValueAndWarp(OFFSET);
        m_origin->updateWindowDecos();

        if (m_neighbour) {
            m_neighbour->m_alpha->setValueAndWarp(1.F);
            m_neighbour->m_renderOffset->setValueAndWarp(OFFSET + STEP * DIRECTION);
            m_neighbour->updateWindowDecos();
        }

        g_pHyprRenderer->damageMonitor(MONITOR);

        if (*PFOREVER && m_neighbour && std::abs(m_delta) >= DISTANCE) {
            finish();
            if (!m_origin)
                start(MONITOR);
        }
    }

    void finish() {
        if (!m_origin)
            return;
        if (!validOrigin()) {
            cancel();
            return;
        }

        static auto PCANCELRATIO = CConfigValue<Config::FLOAT>("gestures:workspace_swipe_cancel_ratio");
        static auto PFORCESPEED  = CConfigValue<Config::INTEGER>("gestures:workspace_swipe_min_speed_to_force");

        // Too short to have gone anywhere: put everything back, no animation.
        if (!m_neighbour || std::abs(m_delta) < 2) {
            cancel();
            return;
        }

        const auto MONITOR   = m_monitor.lock();
        const auto ORIGIN    = m_origin;
        const auto NEIGHBOUR = m_neighbour;
        const auto STEP      = step(MONITOR);
        const int  DIRECTION = m_delta < 0 ? -1 : 1;
        const bool FAST      = *PFORCESPEED != 0 && m_avgSpeed >= *PFORCESPEED;
        const bool COMMIT    = FAST || std::abs(m_delta) >= swipeDistance() * *PCANCELRATIO;

        // Our own activation emits the signals that otherwise cancel the swipe.
        m_listeners = {};

        if (!COMMIT) {
            *NEIGHBOUR->m_renderOffset = STEP * DIRECTION;
            *ORIGIN->m_renderOffset    = Vector2D{};
        } else {
            const auto ORIGINOFFSET    = ORIGIN->m_renderOffset->value();
            const auto NEIGHBOUROFFSET = NEIGHBOUR->m_renderOffset->value();

            MONITOR->changeWorkspace(NEIGHBOUR);
            NEIGHBOUR->ready();

            if (m_origin != ORIGIN) // something reacting to the switch ended this swipe
                return;
            if (!MONITOR->m_enabled || ORIGIN->m_monitor != MONITOR || MONITOR->m_activeWorkspace != NEIGHBOUR) {
                cancel();
                return;
            }

            // Continue the switch animation from where the fingers left off.
            NEIGHBOUR->m_renderOffset->setValue(NEIGHBOUROFFSET);
            NEIGHBOUR->m_alpha->setValueAndWarp(1.F);
            ORIGIN->m_renderOffset->setValue(ORIGINOFFSET);
            *ORIGIN->m_renderOffset = STEP * -DIRECTION;
            ORIGIN->m_alpha->setValueAndWarp(1.F);

            g_pInputManager->unconstrainMouse();
        }

        ORIGIN->m_forceRendering    = m_originBase.forced;
        NEIGHBOUR->m_forceRendering = m_neighbourBase.forced;

        g_pHyprRenderer->damageMonitor(MONITOR);
        restoreLayers(MONITOR);
        reset();
        g_pInputManager->refocus();
    }

    void cancel() {
        if (!m_origin)
            return;

        m_listeners = {};
        setNeighbour(nullptr);
        restore(m_origin, m_originBase);

        if (const auto MONITOR = m_monitor.lock()) {
            restoreLayers(MONITOR);
            g_pHyprRenderer->damageMonitor(MONITOR);
        }
        reset();
    }

    void reset() {
        m_listeners = {};
        m_timer->updateTimeout(std::nullopt);
        const bool HADNEIGHBOUR = !!m_neighbour;
        m_origin.reset();
        m_neighbour.reset();
        m_monitor.reset();
        m_delta            = 0;
        m_initialDirection = 0;
        m_avgSpeed         = 0;
        m_speedPoints      = 0;
        if (HADNEIGHBOUR)
            Desktop::globalWindowController()->updateSuspendedStates();
    }

    // Leaves a workspace alone if anything else moved it since.
    void restore(const PHLWORKSPACE& ws, const SBaseline& base) const {
        ws->m_forceRendering = base.forced;
        if (ws != m_origin && ws->visible())
            return;
        if (!ws->m_renderOffset->isBeingAnimated())
            ws->m_renderOffset->setValueAndWarp(base.offset);
        if (!ws->m_alpha->isBeingAnimated())
            ws->m_alpha->setValueAndWarp(base.alpha);
        ws->updateWindowDecos();
    }

    void setNeighbour(const PHLWORKSPACE& ws) {
        if (ws == m_neighbour)
            return;

        if (m_neighbour) {
            restore(m_neighbour, m_neighbourBase);
            m_neighbour.reset();
            Desktop::globalWindowController()->updateSuspendedStates();
        }

        if (!ws) {
            m_timer->updateTimeout(std::nullopt);
            return;
        }

        m_neighbour     = ws;
        m_neighbourBase = acquire(ws);
        tick();
    }

    // Keeps the preview live: Hyprland only un-suspends windows of visible workspaces, and only
    // sends idle frame callbacks to the active one. Repeated because any other
    // updateSuspendedStates() during the swipe suspends them again.
    void tick() {
        const auto MONITOR = m_monitor.lock();
        if (!m_neighbour || !MONITOR)
            return;

        for (const auto& w : Desktop::windowState()->windows()) {
            if (w->mapped() && !w->isHidden() && w->m_workspace == m_neighbour)
                w->setSuspended(false);
        }
        g_pHyprRenderer->sendFrameEventsToWorkspace(MONITOR, m_neighbour, Time::steadyNow());

        const float HZ = std::clamp(MONITOR->m_refreshRate, 30.F, 240.F);
        m_timer->updateTimeout(std::chrono::microseconds(sc<int64_t>(1000000.F / HZ)));
    }

    // Hide the bars again if the workspace we ended on has a fullscreen window.
    static void restoreLayers(const PHLMONITOR& monitor) {
        const auto WORKSPACE = monitor->m_activeWorkspace;
        if (!WORKSPACE)
            return;

        const auto FSWINDOW = Fullscreen::controller()->getFullscreenWindow(WORKSPACE);
        const auto MODE     = FSWINDOW ? Fullscreen::controller()->getFullscreenModes(FSWINDOW).internal : Fullscreen::FSMODE_NONE;
        const auto SPACE    = WORKSPACE->space();
        const bool HIDE     = MODE == Fullscreen::FSMODE_FULLSCREEN &&
            (!Fullscreen::controller()->layoutManagedFS(FSWINDOW) || (SPACE && SPACE->algorithm() && Fullscreen::controller()->hasFullscreen(WORKSPACE, true)));

        for (const auto& ls : monitor->m_layerSurfaceLayers[2])
            *ls->alpha()[Desktop::View::LS_ALPHA_FADE] = HIDE ? 0.F : 1.F;
    }

    SP<CEventLoopTimer> m_timer;

    PHLMONITORREF       m_monitor;
    PHLWORKSPACE        m_origin; // set while a swipe is in progress
    PHLWORKSPACE        m_neighbour;
    SBaseline           m_originBase, m_neighbourBase;

    double              m_delta            = 0;
    int                 m_initialDirection = 0;
    double              m_avgSpeed         = 0;
    int                 m_speedPoints      = 0;

    struct {
        CHyprSignalListener disconnect, destroy, monitorChanged, activeChanged;
    } m_listeners;
};

static void removeGesture() {
    if (g_fingers)
        (void)g_pTrackpadGestures->removeGesture(g_fingers, TRACKPAD_GESTURE_DIR_HORIZONTAL, Input::HL_MODIFIER_NONE, DELTA_SCALE, false);
    g_fingers = 0;
}

static int luaEnable(lua_State* L) {
    const auto FINGERS = lua_isnoneornil(L, 1) ? 3 : lua_tointeger(L, 1);
    if (FINGERS < 2 || FINGERS > 9) {
        lua_pushboolean(L, false);
        lua_pushstring(L, "fingers must be between 2 and 9");
        return 2;
    }

    removeGesture();
    const auto RESULT = g_pTrackpadGestures->addGesture(makeUnique<CLiveSwipeGesture>(), FINGERS, TRACKPAD_GESTURE_DIR_HORIZONTAL, Input::HL_MODIFIER_NONE, DELTA_SCALE, false);
    if (!RESULT) {
        lua_pushboolean(L, false);
        lua_pushstring(L, RESULT.error().c_str());
        return 2;
    }

    g_fingers = FINGERS;
    lua_pushboolean(L, true);
    return 1;
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    g_handle = handle;

    // Hyprland turns the throw into a "failed to load plugin" notification.
    if (std::string{__hyprland_api_get_hash()} != __hyprland_api_get_client_hash())
        throw std::runtime_error("[swipe-live] built for a different Hyprland");

    if (!HyprlandAPI::addLuaFunction(handle, "swipe_live", "enable", luaEnable))
        throw std::runtime_error("[swipe-live] could not register hl.plugin.swipe_live.enable");

    return {"swipe-live", "Live, wrapping workspace swipe", "mshnwq", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    removeGesture();

    // Hyprland keeps the gesture of a swipe in progress alive. End that swipe, or it would call
    // into this library after it is unloaded.
    if (g_instances > 0)
        g_pTrackpadGestures->gestureEnd(IPointer::SSwipeEndEvent{.timeMs = 0, .cancelled = true});
}
