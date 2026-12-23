#!/usr/bin/env python3
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
"""Model of the chat input's layout loop (CLDMotionBlur.x) and of the guard that cuts it (CLDLayoutGuard.m).

Two boards (emoji, «+») each lay out a grid; TikTok resets the grid in every pass of its board, and a reset grid sets its own
offset. A layout turn ends when no view is marked. Checks: the old veil never settles, the new one does (with a finger, a glide
or an animation too); the guard cuts a loop, gives each cut view one fresh pass, does not mend again within 3 s, and never
touches a layout that settles by itself.
"""
PASS = 0.004   # s, one pass of a board
CUT_AT, CUT_AFTER, CUT_AGAIN, MEND_GAP = 60, 0.7, 0.12, 3.0

class Grid:
    def __init__(s, name): s.name, s.offset, s.tracking, s.veil = name, 0, False, None
class World:
    def __init__(s, new, guard=False, stubborn=False):
        s.new, s.guard, s.stubborn = new, guard, stubborn
        s.a, s.b = Grid('emoji'), Grid('plus')
        s.marked, s.veils, s.want, s.animating = set(), [], None, False
        s.t, s.cuts, s.mended, s.cut_views, s.blank = 0.0, 0, {}, [], set()
    def mark(s, g): s.marked.add(g)
    def drop(s, g):
        g.veil = None; s.veils.remove(g); s.mark(g)
    def put(s, g):
        if g.veil: return
        for o in list(s.veils): s.drop(o)
        g.veil = True; s.veils.append(g); s.mark(g)
    def moved(s, g):
        if not s.new: s.put(g); return
        if s.want is g or g.veil or not (g.tracking or s.animating): return
        s.want = g
    def set_offset(s, g, v):
        same = g.offset == v
        g.offset = v
        if s.new and same: return
        s.moved(g)
    def layout(s, g):
        s.blank.add(g)
        s.set_offset(g, 0 if not s.new else g.offset and 0)   # the reset grid's own offset
        s.blank.discard(g)
        if s.stubborn: s.mark(g)                               # a loop of somebody else's making
    def turn(s, limit=4000):
        """one turn of the run loop: True when it settled by itself"""
        start, n, cut, settled = s.t, {}, set(), True
        for _ in range(limit):
            todo = [g for g in (s.a, s.b) if g in s.marked and g not in cut]
            if not todo: break
            g = todo[0]; s.marked.discard(g)
            n[g] = n.get(g, 0) + 1; s.t += PASS
            if s.guard and n[g] >= CUT_AT and s.t - start > (CUT_AGAIN if s.cuts else CUT_AFTER):
                cut.add(g); s.cuts += 1; s.cut_views.append(g); s.blank.add(g); settled = False; continue
            s.layout(g)
        else: return None                                      # never ends: the freeze
        s.marked -= cut
        s.last = s.t - start
        return settled
    def mend(s):
        cut, s.cut_views = s.cut_views, []
        did = 0
        for g in cut:
            if g in s.mended and s.t - s.mended[g] < MEND_GAP: continue
            s.mended[g] = s.t; s.mark(g); did += 1
        return did
    def tick(s):
        w, s.want = s.want, None
        if w and s.new: s.put(w)

def opened(w):
    w.mark(w.a); w.mark(w.b)
    return w.turn()
ok = []
def check(name, cond): ok.append(cond); print(('ok   ' if cond else 'FAIL ') + name)

check('the old veil: opening the input never settles', opened(World(False)) is None)
w = World(True); check('the new veil: it settles', opened(w) is True and not w.veils)
for name, tr, an in (('a finger on the grid', True, False), ('the keyboard is animating', False, True), ('both', True, True)):
    w = World(True); w.a.tracking = tr; w.animating = an; w.a.offset = w.b.offset = 30
    r = [opened(w)]
    for _ in range(12): w.tick(); r.append(w.turn())
    check(f'the new veil, {name}: every turn settles, one veil at most', all(x is True for x in r) and len(w.veils) <= 1)
w = World(True); w.a.tracking = True; r = []
for i in range(1, 40): w.set_offset(w.a, i * 7); w.tick(); r.append(w.turn())
check('scrolling the grid still gets its veil', w.a.veil and all(r))
w = World(False, guard=True); r = opened(w)
check(f'the guard cuts the old loop ({w.last:.2f} s)', r is False and w.last < 1.2)
w = World(True, guard=True, stubborn=True); opened(w); first = w.last; m1 = w.mend(); w.turn(); second = w.last; m2 = w.mend()
check(f'a loop that comes back: cut faster ({first:.2f} then {second:.2f} s), mended once', m1 >= 1 and m2 == 0 and second < first)
w.t += 5; w.mark(w.a); w.turn(); check('3 s later it may be mended again', w.mend() >= 1)
w = World(True, guard=True, stubborn=True); opened(w); w.stubborn = False; w.mend(); r = w.turn()
check('the loop is gone: the fresh pass leaves a whole view', r is True and not w.blank)
w = World(True, guard=True); check('a layout that settles is never cut', all(opened(w) for _ in range(200)) and w.cuts == 0)
print('all passed' if all(ok) else 'FAILED'); raise SystemExit(not all(ok))
