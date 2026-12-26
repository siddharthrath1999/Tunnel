#!/usr/bin/env python3
"""Measures Tunnel beside VLC on this Mac, from the outside, and prints what it finds.

  scripts/compare-vlc.py <folder> films <1080p film> <4K film>    makes the two films for the speed part
  scripts/compare-vlc.py <folder> speed                           opening a film, and ten seconds on and back
  scripts/compare-vlc.py <folder> power <film> ...                power and processor time, two minutes a turn

<folder> is on the startup disk and holds the copies measured, never the ones people use: Tunnel.app
(build/Tunnel.app under another identity, as scripts/check-app.sh makes them) and VLC.app (the same,
as app.tunnel.bench.vlc). Both play without sound, in full screen, with their usual settings. Leave
the Mac alone meanwhile: a turn somebody disturbs is taken again. The terminal needs macOS's leave to
see the screen and press keys.

Power is the whole Mac's, from its own meter (AppleSmartBattery's SystemLoad), which macOS brings up
to date once a minute: a player opens, the minute it opened in is thrown away, and the next one counts.
The players take turns as Tunnel, VLC, VLC, Tunnel. A minute in which something else keeps the Mac busy
is taken again: it can add as much as either player takes (LIMIT, below).
"""
import json, os, re, signal, subprocess, sys, time

here = os.path.dirname(os.path.abspath(__file__))
folder, job, films = sys.argv[1], sys.argv[2], sys.argv[3:]
tool = os.path.join(folder, 'measure')
options = {
    'Tunnel': [],
    'VLC': ['--no-macosx-recentitems', '--macosx-continue-playback', '2', '--no-video-title-show',
            '--no-metadata-network-access', '--gain', '0', '--short-jump-size', '10'],
}
app = lambda name: os.path.join(folder, name + '.app')
os.environ.update(TUNNEL_SELFTEST='qa', TUNNEL_PROBE='watch', TUNNEL_TEST_VOLUME0='1')


def output(*command):
    return subprocess.run(command, capture_output=True, text=True).stdout


def idle():
    return int(re.search(r'"HIDIdleTime" = (\d+)', output('ioreg', '-c', 'IOHIDSystem', '-r', '-d', '1')).group(1)) / 1e9


def locked():
    return '"CGSSessionScreenIsLocked"=Yes' in output('ioreg', '-n', 'Root', '-d1')


def make_tool():
    source = os.path.join(folder, 'main.swift')
    with open(os.path.join(here, 'measure-player.swift')) as f, open(source, 'w') as g:
        g.write(f.read())
    subprocess.run(['xcrun', 'swiftc', '-O', '-suppress-warnings', source, '-o', tool], check=True)


def make_films(full, ultra):
    """The film's second, in its picture: a magenta block, then nine bits."""
    box = "drawbox=x=iw*%.2f:y=ih*0.62:w=iw*%.2f:h=ih*0.08:color=%s:t=fill"
    code = [box % (0.1, 0.8, 'black'), box % (0.1, 0.08, '0xFF00FF')]
    code += [box % (0.18 + 0.08 * k, 0.08, 'white') + ":enable='gte(mod(floor(t/%d),2),1)'" % 2 ** k for k in range(9)]
    code = ','.join(code)
    shape = 'scale=%d:%d:force_original_aspect_ratio=decrease,pad=%d:%d:-1:-1,'
    common = ['ffmpeg', '-v', 'error', '-y', '-t', '260']
    subprocess.run(common + ['-i', full, '-map', '0:v:0', '-map', '0:a:0', '-vf', shape % (1920, 1080, 1920, 1080) + code,
                   '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '19', '-pix_fmt', 'yuv420p', '-c:a', 'aac',
                   os.path.join(folder, 's-1080p.mp4')], check=True)
    subprocess.run(common + ['-i', ultra, '-map', '0:v:0', '-map', '0:a:0', '-vf',
                   shape % (3840, 2160, 3840, 2160) + 'format=yuv420p10le,' + code + ',format=p010le', '-pix_fmt', 'p010le',
                   '-c:v', 'hevc_videotoolbox', '-profile:v', 'main10', '-b:v', '45M', '-g', '240', '-c:a', 'aac',
                   os.path.join(folder, 's-4k.mkv')], check=True)


def speed():
    for film in ('s-1080p.mp4', 's-4k.mkv'):
        for turn in (('Tunnel', 'VLC'), ('VLC', 'Tunnel')):
            for name in turn:
                for mode, times in (('open', '5'), ('jump', '10')):
                    print(film, name, output(tool, mode, app(name), times, os.path.join(folder, film), *options[name]).strip().replace('\n', '; '), flush=True)


def meter():
    text = output('ioreg', '-rn', 'AppleSmartBattery')
    return tuple(int(re.search('"%s"=(\\d+)' % key, text).group(1)) for key in ('AccumulatedSystemLoad', 'SystemLoadAccumulatorCount'))


def next_minute():
    """Waits until the meter is brought up to date."""
    last = meter()
    while True:
        now = meter()
        if now != last:
            return now
        time.sleep(0.5)


def busy():
    """What every process, macOS's own core among them, took of a processor core over 45 seconds, in percent, and all together."""
    text = output('top', '-l', '2', '-s', '45', '-n', '25', '-o', 'cpu', '-stats', 'cpu,command')
    text = text[text.rindex('CPU usage:'):]
    cores = os.cpu_count()
    everything = cores * (100 - float(re.search(r'([\d.]+)% idle', text).group(1)))
    each = {}
    for spent, name in re.findall(r'^([\d.]+)\s+(\S.*?)\s*$', text, re.M):
        each[name] = each.get(name, 0) + float(spent)
    return each, everything


def turn(name, film, tries=8):
    """One reading, or None. A minute somebody used the Mac, or something else was busy, is taken again."""
    for _ in range(tries):
        while locked() or idle() < 120:
            time.sleep(3)
        pid = output(tool, 'start', app(name), film, *options[name]).strip()
        if not pid.isdigit():
            sys.exit(f'{name}: {pid}')
        ready = time.time()
        next_minute()
        if time.time() - ready < 12:
            next_minute()
        first = meter()
        each, everything = busy()
        last = next_minute()
        quiet = idle() > time.time() - ready - 3
        os.kill(int(pid), signal.SIGTERM)
        own = each.pop(name, 0) + each.pop('VTDecoderXPCServ', 0) + each.pop('VTDecoderXPCService', 0)
        window = each.pop('WindowServer', 0)
        rest = everything - own - window
        print(json.dumps(dict(
            film=os.path.basename(film), player=name, watts=round((last[0] - first[0]) / (last[1] - first[1]) / 1000, 2),
            own=round(own), window_server=round(window), rest=round(rest), quiet=quiet,
            others=', '.join(f'{k} {v:.0f}' for k, v in sorted(each.items(), key=lambda x: -x[1])[:5]))), flush=True)
        if quiet and rest < limit:
            return
        print('  ' + ('something else was busy' if quiet else 'somebody used the Mac') + ': taken again', flush=True)
        time.sleep(1)


# Of one core, in percent: more than this for everything but the player, and the minute doesn't count.
# (Half a core of something else adds about a watt, as much as sets the players apart.)
limit = float(os.environ.get('LIMIT', 100))
make_tool()
awake = subprocess.Popen(['caffeinate', '-di', '-w', str(os.getpid())])
if job == 'films':
    make_films(*films)
elif job == 'speed':
    speed()
elif job == 'power':
    for film in films:
        for name in ('Tunnel', 'VLC', 'VLC', 'Tunnel'):
            turn(name, film)
