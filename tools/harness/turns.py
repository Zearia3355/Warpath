#!/usr/bin/env python3
"""Keep the test tools from swamping the PC, however many sessions and worktrees use them at once.

    python tools/harness/turns.py        # who has the turn, who is waiting, how many slots are in use

Two limits, both for the whole machine:

  The turn   run_full.run_jobs (affected.py --run and run_full.py) holds it, so one big run goes at a
             time. The rest queue, first come first served, and say who they are waiting for.
  The slots  every process that boots the addon (harness.Wow: tests, renders, scripts of your own that
             import the harness) holds one of SLOTS until it exits. A run uses JOBS of them; the others
             are for a single test or a render meanwhile.

Both are operating-system file locks, so a process that crashes or is killed lets go by itself: there is
nothing to clean up. The files are in ~/.warpath-turns, which every worktree and clone shares (not in
AppData: the desktop app and the Store's Python each see a private copy of it).
"""
import json, os, subprocess, sys, time
from pathlib import Path

HOME = Path(os.environ.get("WARPATH_TURNS") or Path.home() / ".warpath-turns")   # the variable is for test_turns.py
SLOTS = 8               # harness processes at once, PC-wide
JOBS = 6                # of those, how many one run uses. The full suite, 2026-12-21, WoW running: 6 took 255 s, 8 took
                        # 217 s but leaves no slot for anyone else
POLL = 1.0              # seconds between looks while waiting
REMIND = 300            # seconds between "still waiting" lines
FAR = 1 << 30           # the locked byte: far past the text, because Windows won't let others read a locked byte
HELD = "WARPATH_SLOT"   # set once a process has a slot: its children (mutate_*.py runs tests) share it
_keep = []              # locks and handles held until the process exits


def _lock(path):
    """Lock a file without waiting: the open descriptor, or None if another process has it."""
    try:
        fd = os.open(path, os.O_RDWR | os.O_CREAT, 0o666)
    except PermissionError:      # Windows: being deleted this moment
        return None
    try:
        if os.name == "nt":
            import msvcrt
            os.lseek(fd, FAR, os.SEEK_SET)
            msvcrt.locking(fd, msvcrt.LK_NBLCK, 1)
        else:
            import fcntl
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        os.close(fd)
        return None
    return fd


def _write(fd, info):
    data = json.dumps(info).encode()
    os.lseek(fd, 0, os.SEEK_SET)
    os.write(fd, data)
    os.ftruncate(fd, len(data))


def _read(path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}


def _held(path):
    """Whether a live process holds this file."""
    if not path.exists():
        return False
    fd = _lock(path)
    if fd is None:
        return True
    os.close(fd)
    return False


def _me():
    here = Path(__file__).resolve().parents[2]
    try:
        who = subprocess.run(["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=here, capture_output=True, text=True).stdout.strip()
    except OSError:
        who = ""
    return {"who": who or here.name, "what": Path(sys.argv[0]).name, "pid": os.getpid(), "since": time.time()}


def _describe(info):
    if not info:
        return "another run"
    mins = (time.time() - info["since"]) / 60
    done = f", {info['done']}" if info.get("done") else ""
    return f"{info['who']} ({info['what']}, pid {info['pid']}, {mins:.0f} min{done})"


def _tickets():
    """The live tickets, oldest first. A dead process's ticket is removed on the way."""
    live = []
    for p in sorted(HOME.glob("wait-*")):
        if _held(p):
            live.append(p)
        else:
            try:
                p.unlink()
            except OSError:
                pass
    return live


def say(text):
    print(text, file=sys.stderr, flush=True)


def calm(whole_run=False):
    """Low priority for this process and everything it starts, so the game and the desktop come first. For
    a whole run also: if this process dies, Windows ends what it started, so no tests are left going."""
    if os.name != "nt":
        return
    import ctypes
    from ctypes import wintypes as w

    class Basic(ctypes.Structure):
        _fields_ = [("PerProcessUserTimeLimit", ctypes.c_int64), ("PerJobUserTimeLimit", ctypes.c_int64),
                    ("LimitFlags", w.DWORD), ("MinimumWorkingSetSize", ctypes.c_size_t),
                    ("MaximumWorkingSetSize", ctypes.c_size_t), ("ActiveProcessLimit", w.DWORD),
                    ("Affinity", ctypes.c_size_t), ("PriorityClass", w.DWORD), ("SchedulingClass", w.DWORD)]

    class Extended(ctypes.Structure):
        _fields_ = [("Basic", Basic), ("IoInfo", ctypes.c_uint64 * 6), ("ProcessMemoryLimit", ctypes.c_size_t),
                    ("JobMemoryLimit", ctypes.c_size_t), ("PeakProcessMemoryUsed", ctypes.c_size_t),
                    ("PeakJobMemoryUsed", ctypes.c_size_t)]

    BELOW_NORMAL, KILL_ON_CLOSE, EXTENDED_LIMITS = 0x4000, 0x2000, 9
    k = ctypes.WinDLL("kernel32", use_last_error=True)
    k.GetCurrentProcess.restype = k.CreateJobObjectW.restype = w.HANDLE
    k.CreateJobObjectW.argtypes = [w.LPVOID, w.LPCWSTR]
    k.SetPriorityClass.argtypes = [w.HANDLE, w.DWORD]
    k.SetInformationJobObject.argtypes = [w.HANDLE, ctypes.c_int, w.LPVOID, w.DWORD]
    k.AssignProcessToJobObject.argtypes = [w.HANDLE, w.HANDLE]
    me = k.GetCurrentProcess()
    k.SetPriorityClass(me, BELOW_NORMAL)           # children inherit it
    if not whole_run:
        return
    job, limits = k.CreateJobObjectW(None, None), Extended()
    limits.Basic.LimitFlags = KILL_ON_CLOSE
    if not (job and k.SetInformationJobObject(job, EXTENDED_LIMITS, ctypes.byref(limits), ctypes.sizeof(limits))
            and k.AssignProcessToJobObject(job, me)):
        say(f"turns.py: no job object (error {ctypes.get_last_error()}); a killed run may leave tests going")
    _keep.append(job)


class Turn:
    """with Turn() as t: the PC's one big run is yours. Waits for it, and says who has it."""

    def __enter__(self):
        HOME.mkdir(parents=True, exist_ok=True)
        info = _me()
        ticket = HOME / f"wait-{time.time_ns():020d}-{os.getpid()}"
        mine, t0, told, last = _lock(ticket), time.time(), 0, None
        if mine is not None:
            _write(mine, info)
        try:
            while True:
                ahead = [p for p in _tickets() if p.name < ticket.name]
                self.fd = None if ahead else _lock(HOME / "turn")
                if self.fd is not None:
                    break
                holder = _read(HOME / "turn")
                state = (holder.get("pid"), len(ahead))
                if state != last or time.time() - told >= REMIND:
                    queue = "".join(f"\n  then {_describe(_read(p))}" for p in ahead)
                    say(f"Waiting for the PC's test turn. Running now: {_describe(holder)}{queue}\n"
                        "  This run starts by itself when it's free. Don't start another.")
                    last, told = state, time.time()
                time.sleep(POLL)
        finally:
            if mine is not None:
                os.close(mine)
                try:
                    ticket.unlink()
                except OSError:
                    pass
        if last:
            say(f"The turn is yours after {(time.time() - t0) / 60:.0f} min.")
        self.info = {**info, "since": time.time()}
        _write(self.fd, self.info)
        return self

    def done(self, text):
        """How far the run is, for those waiting."""
        _write(self.fd, {**self.info, "done": text})

    def __exit__(self, *_):
        os.close(self.fd)


def slot():
    """Hold one of the PC's slots until this process exits. harness.Wow calls it at the first boot."""
    if os.environ.get(HELD):
        return
    HOME.mkdir(parents=True, exist_ok=True)
    told = None
    while True:
        for i in range(SLOTS):
            fd = _lock(HOME / f"slot-{i}")
            if fd is not None:
                _keep.append(fd)
                os.environ[HELD] = str(i)
                calm()
                return
        if told is None or time.time() - told >= REMIND:
            say(f"Waiting for a slot: {SLOTS} tests or renders are already running on this PC (turns.py lists the run).")
            told = time.time()
        time.sleep(POLL)


def main():
    HOME.mkdir(parents=True, exist_ok=True)
    print("Running: " + (_describe(_read(HOME / "turn")) if _held(HOME / "turn") else "no big run"))
    for p in _tickets():
        print("Waiting: " + _describe(_read(p)))
    print(f"Slots in use: {sum(_held(HOME / f'slot-{i}') for i in range(SLOTS))} of {SLOTS}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
