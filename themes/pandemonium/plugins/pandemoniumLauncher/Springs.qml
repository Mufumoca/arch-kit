import QtQuick
import qs.Common

// Seats for the results: a result keeps its seat while it is on screen, and springs move the seats.
// A keystroke only changes where the springs pull, so movements blend into each other instead of restarting
Item {
    id: flow

    required property Repeater seats
    // Places outside this range are off screen; pitch is the distance between two neighbours
    property real low: -6
    property real high: 6
    property real pitch: 1
    // How far a newcomer is already in when it appears, 0 to 1
    property real start: 0
    // How quickly everything moves
    property real pace: 1
    // Delay between newcomers, in seconds per neighbour
    property real stagger: 0.014
    // Speed of the hop that runs through the seats on a keystroke
    property real punch: 0
    // Follows the place of the selected result
    property real spot: 0
    readonly property alias moving: clock.running

    property var all: []
    property var lead: [0, 0]
    property real aim: 0

    // Exact solution of a damped spring, so the motion is the same at 60 and 180 Hz; true while it still moves
    function spring(s, goal, w, z, dt, eps) {
        const d = s[0] - goal, v = s[1];
        if (Math.abs(d) < eps && Math.abs(v) < eps * 20) {
            s[0] = goal;
            s[1] = 0;
            return false;
        }
        const e = Math.exp(-z * w * dt);
        if (z >= 1) {
            const c = v + w * d;
            s[0] = goal + (d + c * dt) * e;
            s[1] = (v - w * c * dt) * e;
        } else {
            const f = w * Math.sqrt(1 - z * z), co = Math.cos(f * dt), si = Math.sin(f * dt);
            s[0] = goal + e * (d * co + (v + z * w * d) / f * si);
            s[1] = e * (v * co - (z * w * v + w * w * d) / f * si);
        }
        return true;
    }

    function outside(x) {
        return x < low - pitch || x > high + pitch;
    }
    function free(i) {
        all[i].key = "";
        seats.itemAt(i).seated = false;
    }
    // An empty seat, or else the one that is closest to being gone
    function take() {
        let best = -1, least = 1;
        for (let i = 0; i < all.length; i++) {
            const s = all[i];
            if (!s.key)
                return i;
            const left = s.away ? s.show[0] : outside(s.goal) ? 0.5 : 1;
            if (left < least) {
                least = left;
                best = i;
            }
        }
        return best;
    }

    // rows: { key, entry, flat, place, lit, hot }. fresh: these are new results rather than a scrolled view of the old ones
    function lay(rows, spotAt, fresh, jump) {
        jump = jump || Theme.reduceMotion;
        while (all.length < seats.count)
            all.push({ key: "", goal: 0, away: false, wait: 0, kick: 0, raise: 0, place: [0, 0], show: [0, 0], hop: [0, 0], lift: [0, 0] });
        const at = {};
        for (let i = 0; i < all.length; i++)
            if (all[i].key)
                at[all[i].key] = i;

        const kept = new Set(), arriving = [];
        let drift = 0, speed = 0, nearest = Infinity;
        for (const r of rows) {
            const i = at[r.key];
            if (i === undefined) {
                if (!outside(r.place))
                    arriving.push(r);
                continue;
            }
            const s = all[i];
            if (!s.away && Math.abs(r.place - spotAt) < nearest) {
                nearest = Math.abs(r.place - spotAt);
                drift = s.place[0] - r.place;
                speed = s.place[1];
            }
            kept.add(i);
            fill(i, r);
        }
        for (let i = 0; i < all.length; i++) {
            if (!all[i].key || kept.has(i))
                continue;
            all[i].away = true;
            all[i].raise = 0;
            Object.assign(seats.itemAt(i), { away: true, lit: false, flat: -1, hot: -1 });
        }
        // Scrolled in: come from the side together with the neighbours
        drift = fresh ? 0 : Math.max(low - high, Math.min(high - low, drift));
        for (const r of arriving) {
            const i = take();
            if (i < 0)
                break;
            const s = all[i];
            s.key = r.key;
            s.place = [r.place + drift, fresh ? 0 : speed];
            s.show = [fresh ? start : 1, 0];
            s.hop = [0, 0];
            s.lift = [0, 0];
            s.kick = 0;
            s.wait = fresh ? Math.min(0.09, Math.abs(r.place - spotAt) / pitch * stagger) : 0;
            fill(i, r);
        }
        aim = spotAt;
        if (jump) {
            lead = [aim, 0];
            for (let i = 0; i < all.length; i++) {
                const s = all[i];
                if (!s.key)
                    continue;
                s.place = [s.goal, 0];
                s.show = [1, 0];
                s.hop = [0, 0];
                s.lift = [s.raise, 0];
                s.wait = s.kick = 0;
                if (s.away || outside(s.goal))
                    free(i);
                else
                    draw(i);
            }
            spot = aim;
            clock.running = false;
            return;
        }
        for (let i = 0; i < all.length; i++)
            if (all[i].key)
                draw(i);
        clock.running = true;
    }
    function fill(i, r) {
        const s = all[i];
        // Far off screen all places are the same, so nothing has to race across to get there
        s.goal = Math.max(low - pitch * 1.5, Math.min(high + pitch * 1.5, r.place));
        s.away = false;
        s.raise = r.raise ?? (r.lit ? 1 : 0);
        Object.assign(seats.itemAt(i), { entry: r.entry, flat: r.flat, hot: r.hot, lit: r.lit, away: false, seated: true });
    }
    function draw(i) {
        const s = all[i], seat = seats.itemAt(i);
        seat.place = s.place[0];
        seat.show = s.show[0];
        seat.hop = s.hop[0];
        seat.lift = s.lift[0];
    }

    // New places for what is already seated: goals maps a key to { place, raise }
    function steer(goals, spotAt) {
        aim = spotAt;
        for (let i = 0; i < all.length; i++) {
            const s = all[i], g = goals[s.key];
            if (!s.key || s.away || !g)
                continue;
            s.goal = g.place;
            s.raise = g.raise;
            if (!Theme.reduceMotion)
                continue;
            s.place = [s.goal, 0];
            s.lift = [s.raise, 0];
            draw(i);
        }
        if (Theme.reduceMotion)
            spot = lead[0] = aim;
        else
            clock.running = true;
    }

    // Answer a keystroke with a small wave that starts at the selected result, or at the given place
    function kick(from) {
        const at = from ?? aim;
        if (Theme.reduceMotion || !punch)
            return;
        for (const s of all)
            if (s.key && !s.away && s.kick <= 0)
                s.kick = 0.001 + Math.min(0.12, Math.abs(s.goal - at) / pitch * 0.014);
        clock.running = true;
    }

    function step(dt) {
        let busy = spring(lead, aim, 18 * pace, 1, dt, pitch * 0.002);
        spot = lead[0];
        for (let i = 0; i < all.length; i++) {
            const s = all[i];
            if (!s.key)
                continue;
            let on = spring(s.place, s.goal, 16 * pace, 1, dt, pitch * 0.002);
            if (s.wait > 0) {
                s.wait -= dt;
                on = true;
            } else {
                on = spring(s.show, s.away ? 0 : 1, (s.away ? 17 : 16) * pace, s.away ? 1 : 0.8, dt, 0.002) || on;
            }
            if (s.kick > 0) {
                s.kick -= dt;
                on = true;
                if (s.kick <= 0)
                    s.hop[1] += punch * Math.max(0, 1 - s.hop[0] * 40 / punch);
            }
            on = spring(s.hop, 0, 20, 0.7, dt, 0.05) || on;
            on = spring(s.lift, s.raise, 19, 0.72, dt, 0.002) || on;
            if (s.away ? s.show[0] < 0.02 : outside(s.goal) && outside(s.place[0])) {
                free(i);
                continue;
            }
            draw(i);
            busy = on || busy;
        }
        clock.running = busy;
    }

    FrameAnimation {
        id: clock
        running: false
        // After a slow frame carry on from where things were rather than skipping ahead
        onTriggered: flow.step(Math.min(frameTime, 0.034))
    }
}
