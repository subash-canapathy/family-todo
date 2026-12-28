"""CI only: runs the system checks of lib/probe on the connected Android emulator, by pressing the
app's own buttons (docs/evals/probe-free-builds.md, PR-1 and PR-6 to PR-10). It goes away with lib/probe.
Usage: android.py <app.apk>"""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

APP = 'io.github.subashcanapathy.familytodo'
TASK = 'Made-up task: oat milk'
failed = []


def adb(*words):
    done = subprocess.run(['adb', 'shell', *words], capture_output=True, text=True, timeout=60)
    return (done.stdout + done.stderr).strip()


def result(name, ok, what):
    print('PASS' if ok else 'FAIL', name, what, flush=True)
    if not ok:
        failed.append(name)


def screen():
    """Everything on the screen, as (words, middle, node)."""
    for _ in range(5):
        adb('uiautomator', 'dump', '/sdcard/screen.xml')
        try:
            nodes = ET.fromstring(adb('cat', '/sdcard/screen.xml')).iter('node')
        except ET.ParseError:
            time.sleep(1)
            continue
        found = []
        for node in nodes:
            left, top, right, bottom = map(int, re.findall(r'-?\d+', node.get('bounds')))
            words = node.get('text') or node.get('content-desc')
            found.append((words, ((left + right) // 2, (top + bottom) // 2), node))
        return found
    return []


def find(pattern, seconds=20):
    """The last thing on the screen whose words match, so that the newest line of the page wins."""
    end = time.time() + seconds
    while True:
        seen = screen()
        for words, middle, _ in reversed(seen):
            if re.search(pattern, words):
                return words, middle
        if time.time() > end:
            print(f'  not on screen: {pattern}; there is:', [words for words, _, _ in seen if words][-15:])
            return None, None


def tap(pattern, seconds=20):
    _, middle = find(pattern, seconds)
    if middle:
        adb('input', 'tap', *map(str, middle))
        time.sleep(1)
    return bool(middle)


def open_checks():
    adb('am', 'start', '-W', '-n', f'{APP}/.MainActivity')
    words, _ = find('^(System checks|Save a made-up secret)$', 40)
    if words == 'System checks':
        tap('^System checks$')
        find('^Save a made-up secret$')


def running():
    return adb('pidof', APP)


def leave_and_kill():
    """Ends the process as Android does to save memory. A force-stop would also drop the alarm."""
    adb('input', 'keyevent', 'HOME')
    for _ in range(8):
        time.sleep(0.5)
        adb('am', 'kill', APP)
        if not running():
            return True
    return False


def secret(pattern):
    words, _ = find(pattern + r': made-up-\d+')
    return words and re.search(r'made-up-\d+', words)[0]


def alarm(name, doze):
    open_checks()
    tap('^Set an alarm')
    if not find('^Alarm set')[0]:
        return result(name, False, 'the alarm was not set')
    killed = leave_and_kill()
    state = ''
    if doze:
        adb('dumpsys', 'battery', 'unplug')
        adb('input', 'keyevent', 'SLEEP')
        print(' ', adb('dumpsys', 'deviceidle', 'force-idle'))
    early = 'buy oat milk' in adb('dumpsys', 'notification', '--noredact')
    shown = False
    for _ in range(150):
        shown = 'buy oat milk' in adb('dumpsys', 'notification', '--noredact')
        if shown:
            break
        time.sleep(1)
    if doze:
        state = adb('dumpsys', 'deviceidle', 'get', 'deep')
        adb('dumpsys', 'deviceidle', 'unforce')
        adb('dumpsys', 'battery', 'reset')
        adb('input', 'keyevent', 'WAKEUP')
        adb('wm', 'dismiss-keyguard')
    open_checks()
    tap('^Show the last alarm')
    words, _ = find('^The last alarm came')
    late = int(re.search(r'-?\d+', words)[0]) if words else None
    ok = killed and not early and shown and late is not None and late < 60000 and state in ('', 'IDLE')
    result(name, ok, f'process gone: {killed}, posted before time: {early}, posted: {shown}, late: {late} ms'
                     + (f', Doze: {state}' if doze else ''))


def main():
    subprocess.run(['adb', 'install', '-r', sys.argv[1]], check=True)
    api = int(adb('getprop', 'ro.build.version.sdk'))
    print('Android API', api, adb('getprop', 'ro.build.fingerprint'))

    open_checks()
    tap('^Save a made-up secret')
    saved = secret('^saved in safe store')
    adb('am', 'force-stop', APP)
    open_checks()
    tap('^Read the secret')
    read = secret('^read from safe store')
    result('PR-1', saved and saved == read, f'secret after a restart: saved {saved}, read {read}')

    if api >= 33:
        tap('^Set an alarm')
        tap('^Allow$')
    if api >= 31:
        tap('^Set an alarm')
        result('PR-8', find('^Exact alarms are not allowed yet')[0] and running(), 'the page says the permission is missing')
        tap('^Allow exact alarms')
        tap('(?i)^allow setting alarms')
        if 'allow' not in adb('appops', 'get', APP, 'SCHEDULE_EXACT_ALARM'):
            print('  the switch in Settings was not found, so the permission is set from outside:',
                  [words for words, _, _ in screen() if words])
            adb('appops', 'set', APP, 'SCHEDULE_EXACT_ALARM', 'allow')
        print('  exact alarms:', adb('appops', 'get', APP, 'SCHEDULE_EXACT_ALARM'))
        adb('input', 'keyevent', 'BACK')
        time.sleep(1)
    # Doze first: there, Android can hold back a second alarm that comes within nine minutes.
    alarm('PR-7', doze=True)
    alarm('PR-6', doze=False)

    open_checks()
    tap('^Add the widget')
    tap('(?i)^add( to home screen| automatically)?$')
    time.sleep(2)
    killed = leave_and_kill()
    words, middle = find(TASK)
    result('PR-9', killed and words, f'the widget shows its task, process gone: {killed}')
    if middle:
        adb('input', 'tap', *map(str, middle))
        time.sleep(5)
        front = adb('dumpsys', 'activity', 'activities')
        result('PR-10', running() and re.search(r'(ResumedActivity|topResumedActivity).*' + re.escape(APP), front),
               'a tap on the widget opens the app')
    else:
        result('PR-10', False, 'no widget to tap')
    print('failed:', ', '.join(failed) or 'none')
    sys.exit(bool(failed))


main()
