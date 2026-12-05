#!/usr/bin/env python3
"""Builds Repline's exercise drawings from the Everkinetic open data set.

  python3 moves.py <checkout of github.com/everkinetic/data> [catalogue names, one JSON array]

Everkinetic (created by Greg Priday, https://github.com/everkinetic/data) publishes two line
drawings per exercise, the start and the end of the movement, under CC BY-SA 4.0: free to use in a
paid app as long as the author is credited and the drawings stay under the same licence. That is
why they are in this public repository, with the credit in NOTICE.md and in the app's Settings.

Writes, for every drawing in TABLE:
  ../app/public/moves/<id>a.svg   the start of the movement
  ../app/public/moves/<id>b.svg   the end
  ../app/src/lib/moves.json       exercise name in the app's catalogue -> drawing id

What changes in a drawing: the white backdrop is dropped so the lines sit on the app's own card
(and can be turned light on the dark theme), and the numbers are rounded (svgo, if installed in
$SVGO). The few exercises the data set only has as bitmaps are traced back into lines (potracer).

TABLE is hand-made and every pair was looked at next to its name: some of the data set's entries
show another exercise than their title says, and those are left out. An exercise that is not in
TABLE keeps Repline's own muscle figure. Never widen it with a fuzzy match: a wrong drawing teaches
a wrong movement.
"""
import json, os, re, subprocess, sys

TABLE = {
    '0003': ["lever shoulder press", "lever seated shoulder press"],
    '0004': ["barbell seated overhead press"],
    '0005': ["dumbbell shrug"],
    '0006': ["dumbbell arnold press"],
    '0007': ["barbell front raise"],
    '0008': ["cable front raise"],
    '0009': ["cable shrug"],
    '0010': ["dumbbell front raise"],
    '0012': ["dumbbell seated shoulder press"],
    '0013': ["smith upright row"],
    '0014': ["barbell upright row"],
    '0015': ["cable upright row"],
    '0016': ["dumbbell upright row"],
    '0017': ["cable bent over one arm lateral raise"],
    '0018': ["dumbbell lateral raise"],
    '0021': ["lying leg raise"],
    '0022': ["smith rear delt row"],
    '0023': ["dumbbell lying rear lateral raise"],
    '0024': ["dumbbell rear delt row_shoulder"],
    '0025': ["cable seated row"],
    '0026': ["barbell reverse grip bent over row"],
    '0028': ["barbell rear delt row"],
    '0029': ["lever t bar row"],
    '0030': ["barbell shrug"],
    '0034': ["cable seated shoulder internal rotation"],
    '0035': ["cable seated rear lateral raise"],
    '0037': ["dumbbell lying one arm rear lateral raise"],
    '0038': ["dumbbell one arm shoulder press"],
    '0039': ["dumbbell one arm upright row"],
    '0041': ["smith shrug"],
    '0042': ["barbell bench press"],
    '0043': ["barbell incline bench press"],
    '0044': ["band incline bench press"],
    '0045': ["barbell bent arm pullover"],
    '0046': ["dumbbell bent arm pullover"],
    '0047': ["lever pec deck fly"],
    '0048': ["cable cross-over variation", "cable standing crossover"],
    '0049': ["barbell close-grip bench press"],
    '0051': ["barbell decline bench press"],
    '0052': ["dumbbell decline bench press"],
    '0053': ["dumbbell decline fly"],
    '0054': ["chest dip"],
    '0055': ["dumbbell bench press"],
    '0056': ["dumbbell fly"],
    '0057': ["cable lying fly"],
    '0058': ["barbell front raise and pullover"],
    '0059': ["dumbbell palms in incline bench press", "dumbbell incline hammer press"],
    '0060': ["cable incline fly"],
    '0061': ["dumbbell incline bench press"],
    '0062': ["dumbbell incline fly"],
    '0063': ["dumbbell incline twisted flyes"],
    '0066': ["lever chest press"],
    '0067': ["barbell guillotine bench press"],
    '0070': ["barbell one arm floor press"],
    '0071': ["dumbbell one arm bench fly"],
    '0075': ["decline push-up"],
    '0077': ["push-up"],
    '0078': ["smith bench press"],
    '0079': ["dumbbell straight arm pullover"],
    '0081': ["smith incline bench press"],
    '0082': ["barbell wide bench press"],
    '0083': ["barbell decline wide-grip press"],
    '0084': ["lever incline chest press"],
    '0085': ["lever decline chest press"],
    '0086': ["inverted row"],
    '0087': ["pull-up"],
    '0088': ["gironda sternum chin"],
    '0089': ["chin-up"],
    '0090': ["pull up (neutral grip)"],
    '0091': ["wide grip pull-up"],
    '0092': ["cable straight arm pulldown"],
    '0093': ["cable underhand pulldown", "cable reverse grip pulldown"],
    '0096': ["cable lateral pulldown with v-bar"],
    '0097': ["cable wide grip lat pulldown", "cable bar lateral pulldown"],
    '0099': ["barbell deadlift"],
    '0100': ["smith deadlift"],
    '0101': ["barbell good morning"],
    '0103': ["hyperextension"],
    '0104': ["back extension on exercise ball"],
    '0105': ["superman"],
    '0107': ["dumbbell deadlift"],
    '0109': ["glute bridge two legs on floor", "low glute bridge on floor"],
    '0112': ["cable kickback", "cable standing hip extension"],
    '0113': ["side plank"],
    '0114': ["barbell lunge"],
    '0115': ["dumbbell lunge"],
    '0117': ["lever lying leg curl"],
    '0118': ["barbell romanian deadlift"],
    '0119': ["lever seated leg curl"],
    '0121': ["dumbbell walking lunge", "walking lunge"],
    '0122': ["barbell full squat", "barbell squat"],
    '0123': ["sled hack squat"],
    '0124': ["smith squat"],
    '0125': ["barbell hack squat"],
    '0126': ["smith hack squat"],
    '0127': ["sled 45° leg press", "sled 45 degrees leg press"],
    '0128': ["barbell rear lunge"],
    '0129': ["dumbbell rear lunge"],
    '0130': ["dumbbell squat"],
    '0131': ["barbell lateral lunge", "barbell side split squat"],
    '0133': ["barbell bench squat"],
    '0134': ["barbell step-up"],
    '0135': ["cable hip adduction"],
    '0136': ["dumbbell bench squat"],
    '0137': ["dumbbell step-up"],
    '0138': ["barbell front squat"],
    '0139': ["barbell front bench squat"],
    '0142': ["lever leg extension"],
    '0143': ["sled 45° narrow stance leg press", "sled 45 degrees narrow stance leg press"],
    '0144': ["sled lying squat"],
    '0145': ["sled closer hack squat"],
    '0146': ["barbell narrow stance squat"],
    '0147': ["barbell single leg split squat"],
    '0148': ["barbell one arm snatch"],
    '0150': ["barbell one arm side deadlift"],
    '0151': ["barbell overhead squat"],
    '0152': ["dumbbell sumo squat"],
    '0154': ["barbell speed squat"],
    '0155': ["band squat"],
    '0156': ["lever seated hip abduction"],
    '0157': ["lever seated hip adduction"],
    '0158': ["weighted sissy squat"],
    '0160': ["barbell wide squat"],
    '0161': ["barbell zercher squat"],
    '0162': ["bench dip with legs on bench"],
    '0163': ["cable incline pushdown"],
    '0164': ["cable incline triceps extension"],
    '0165': ["cable lying triceps extension"],
    '0166': ["cable one arm tricep pushdown"],
    '0168': ["barbell decline close grip to skull press"],
    '0169': ["dumbbell decline triceps extension"],
    '0170': ["ez barbell decline triceps extension"],
    '0171': ["lever seated dip"],
    '0172': ["triceps dip"],
    '0173': ["dumbbell one arm triceps extension (on bench)"],
    '0174': ["ez barbell incline triceps extension", "barbell incline triceps extension skull crusher"],
    '0175': ["barbell jm bench press"],
    '0176': ["cable concentration extension (on knee)"],
    '0177': ["cable kneeling triceps extension"],
    '0179': ["barbell lying close-grip triceps extension"],
    '0181': ["dumbbell lying triceps extension"],
    '0183': ["barbell lying close-grip press"],
    '0186': ["dumbbell lying one arm pronated triceps extension"],
    '0187': ["dumbbell lying one arm supinated triceps extension"],
    '0188': ["close-grip push-up"],
    '0189': ["cable reverse-grip pushdown", "cable reverse grip triceps pushdown (sz bar)"],
    '0191': ["dumbbell seated one arm kickback"],
    '0192': ["dumbbell seated bent over triceps extension"],
    '0193': ["barbell seated overhead triceps extension"],
    '0195': ["smith close-grip bench press"],
    '0196': ["dumbbell kickback"],
    '0198': ["dumbbell standing triceps extension"],
    '0200': ["dumbbell standing one arm extension"],
    '0201': ["barbell standing overhead triceps extension"],
    '0203': ["dumbbell tate press"],
    '0205': ["cable pushdown"],
    '0206': ["cable pushdown (with rope attachment)"],
    '0207': ["cable triceps pushdown (v-bar)"],
    '0209': ["dumbbell incline triceps extension"],
    '0210': ["lever triceps extension"],
    '0211': ["barbell curl"],
    '0212': ["cable curl"],
    '0214': ["dumbbell incline alternate bicep curl"],
    '0216': ["cable hammer curl (with rope)"],
    '0217': ["cable preacher curl"],
    '0218': ["ez barbell close-grip curl"],
    '0219': ["barbell standing close grip curl"],
    '0220': ["dumbbell concentration curl"],
    '0221': ["dumbbell cross body hammer curl"],
    '0222': ["barbell drag curl"],
    '0223': ["dumbbell alternate biceps curl"],
    '0224': ["dumbbell biceps curl"],
    '0225': ["dumbbell prone incline curl"],
    '0226': ["ez barbell curl"],
    '0227': ["dumbbell hammer curl"],
    '0231': ["dumbbell incline inner biceps curl"],
    '0232': ["cable lying bicep curl"],
    '0233': ["cable lying close grip curl"],
    '0235': ["dumbbell lying supine curl"],
    '0236': ["lever preacher curl"],
    '0237': ["dumbbell single arm preacher curl"],
    '0238': ["cable overhead curl"],
    '0239': ["barbell preacher curl"],
    '0240': ["dumbbell preacher hammer curl"],
    '0242': ["barbell seated close-grip concentration curl"],
    '0243': ["dumbbell seated curl"],
    '0245': ["barbell spider curl", "ez barbell spider curl"],
    '0246': ["dumbbell standing inner biceps curl"],
    '0247': ["cable one arm curl"],
    '0248': ["dumbbell standing one arm curl over incline bench"],
    '0249': ["dumbbell preacher curl"],
    '0250': ["barbell standing wide-grip curl"],
    '0251': ["dumbbell zottman curl"],
    '0252': ["dumbbell zottman preacher curl"],
    '0253': ["lever bicep curl"],
    '0257': ["dumbbell standing reverse curl", "dumbbell biceps curl reverse"],
    '0261': ["band alternating biceps curl"],
    '0270': ["ankle circles"],
    '0272': ["barbell seated calf raise"],
    '0273': ["sled calf press on leg press"],
    '0274': ["band calf raise"],
    '0275': ["donkey calf raise"],
    '0276': ["dumbbell seated one leg calf raise"],
    '0278': ["barbell standing rocking leg calf raise"],
    '0279': ["lever seated calf raise"],
    '0280': ["smith reverse calf raises"],
    '0281': ["barbell standing calf raise"],
    '0282': ["lever standing calf raise"],
    '0284': ["air bike"],
    '0285': ["barbell standing ab rollerout"],
    '0286': ["barbell rollerout"],
    '0287': ["hip raise (bent knee)"],
    '0288': ["cable seated crunch"],
    '0289': ["cross body crunch"],
    '0290': ["crunch (legs on stability ball)"],
    '0291': ["crunch (on bench)"],
    '0292': ["decline crunch"],
    '0294': ["dumbbell side bend"],
    '0295': ["crunch (on stability ball)"],
    '0296': ["pull-in (on stability ball)"],
    '0300': ["dumbbell cuban press"],
}


def lines_only(svg):
    """The drawing without its white backdrop, sized by its viewBox alone."""
    svg = re.sub(r'<g fill="#fff">.*?</g>', '', svg, flags=re.S | re.I)
    head = re.match(r'<svg[^>]*>', svg).group(0)
    box = re.search(r'viewBox="([^"]+)"', head).group(1)
    return svg.replace(head, '<svg xmlns="http://www.w3.org/2000/svg" viewBox="%s">' % box, 1)


def traced(png):
    """A bitmap drawing as the same kind of file: dark lines, nothing behind them."""
    import numpy, potrace
    from PIL import Image
    im = Image.open(png).convert('L')
    plist = potrace.Bitmap(numpy.asarray(im) >= 140).trace(turdsize=4)   # the library fills what is False
    d = []
    for curve in plist:
        s = curve.start_point
        d.append('M%.1f %.1f' % (s.x, s.y))
        for seg in curve.segments:
            if seg.is_corner:
                d.append('L%.1f %.1f %.1f %.1f' % (seg.c.x, seg.c.y, seg.end_point.x, seg.end_point.y))
            else:
                d.append('C%.1f %.1f %.1f %.1f %.1f %.1f' % (seg.c1.x, seg.c1.y, seg.c2.x, seg.c2.y, seg.end_point.x, seg.end_point.y))
        d.append('Z')
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d"><g fill="#333"><path fill-rule="evenodd" d="%s"/></g></svg>'
            % (im.width, im.height, ''.join(d)))


def main():
    if len(sys.argv) < 2: sys.exit(__doc__)
    src = sys.argv[1]
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(here, '..', 'app', 'public', 'moves')
    os.makedirs(out, exist_ok=True)
    for f in os.listdir(out): os.remove(os.path.join(out, f))
    by_id = {e['id']: e for e in json.load(open(os.path.join(src, 'dist', 'exercises.json')))}
    known = set(json.load(open(sys.argv[2]))) if len(sys.argv) > 2 else None
    names = {}
    for mid, wanted in TABLE.items():
        for frame, phase, n in (('a', 'relaxation', 1), ('b', 'tension', 2)):
            vec = os.path.join(src, 'dist', 'svg', '%s-%s.svg' % (mid, phase))
            both = all(os.path.exists(os.path.join(src, 'dist', 'svg', '%s-%s.svg' % (mid, p))) for p in ('relaxation', 'tension'))
            svg = lines_only(open(vec).read()) if both else traced(os.path.join(src, 'src', 'images-web', '%s-%d.png' % (by_id[mid]['name'], n)))
            open(os.path.join(out, mid + frame + '.svg'), 'w').write(svg)
        for name in wanted:
            if known is not None and name not in known: sys.exit('not in the catalogue: ' + name)
            if name in names: sys.exit('two drawings for: ' + name)
            names[name] = mid
    svgo = os.environ.get('SVGO')
    if svgo: subprocess.run([svgo, '-q', '-p', '1', '-f', out], check=True)
    with open(os.path.join(here, '..', 'app', 'src', 'lib', 'moves.json'), 'w') as f:
        json.dump(dict(sorted(names.items())), f, ensure_ascii=False, indent=0, separators=(',', ':'))
        f.write('\n')
    size = sum(os.path.getsize(os.path.join(out, f)) for f in os.listdir(out))
    print('%d drawings, %d exercises, %.1f MB' % (len(TABLE), len(names), size / 1e6))


if __name__ == '__main__':
    main()
