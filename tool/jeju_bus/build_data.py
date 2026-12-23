"""버스 정류장과 노선으로 lib/core/constants/jeju_bus_data.dart를 만든다.

    python3 tool/jeju_bus/build_data.py <정류장 CSV>

정류장 CSV는 국토교통부 '전국 버스정류장 위치정보'(공공데이터포털 15067528)에서 제주만 추린 것으로,
stop_id,name,lat,lng 열을 읽는다. 노선이 지나는 정류장의 순서는 lines.json에, 해안선과 버스가 다니지
않는 길은 base_map.json에 있다. 이름이 같은 정류장이 여럿이면 앞뒤 정류장과 가장 가까운 것을 고른다.
"""
import collections
import csv
import json
import math
import pathlib
import re
import sys

HERE = pathlib.Path(__file__).parent
OUT = HERE.parent.parent / 'lib/core/constants/jeju_bus_data.dart'
KM_LNG = 111.32 * math.cos(math.radians(33.3617))
KM_LAT = 110.9
BIG_ROADS = {'201', '202', '222', '282'}


def squeeze(name):
    return re.sub(r'\s+', '', name)


def distance_to(p, a, b):
    """점 p에서 선분 a-b까지의 거리(km)."""
    dx, dy = b[0] - a[0], b[1] - a[1]
    length = dx * dx + dy * dy
    t = max(0, min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / length)) if length else 0
    return math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dy)


def base_name(name):
    return squeeze(re.sub(r'\[.\]', '', name))


def shown_name(name):
    """표지판에 없는 방향 표시를 뺀 이름."""
    name = re.sub(r'\[.\]', '', name)
    name = re.sub(r'\((가상정류소|종점|아라방면|노형로 방향|세화방향|표선방향|출발지)\)', '', name)
    name = name.replace(' / 국립제주트라우마치유센터', '').replace('(하나로마트)', '')
    transfer = re.match(r'(.+환승정류장\d?)\(', name)
    if transfer and '함덕' not in name:
        name = transfer.group(1)
    return re.sub(r'\s+', ' ', name).strip()


def main(stops_csv):
    stops = list(csv.DictReader(open(stops_csv, encoding='utf-8')))
    point = [(float(s['lat']), float(s['lng'])) for s in stops]
    km = [(lng * KM_LNG, lat * KM_LAT) for lat, lng in point]

    def distance(a, b):
        return math.hypot(km[a][0] - km[b][0], km[a][1] - km[b][1])

    exact = collections.defaultdict(list)
    similar = collections.defaultdict(list)
    for i, stop in enumerate(stops):
        exact[squeeze(stop['name'])].append(i)
        similar[base_name(stop['name'])].append(i)

    def candidates(name):
        plain = re.sub(r'\((가상정류소|종점)\)', '', name)
        found = exact[squeeze(name)] or similar[base_name(name)] or similar[base_name(plain)]
        if not found:
            raise SystemExit(f'좌표를 찾지 못한 정류장: {name}')
        return found

    def locate(names):
        """이어진 거리가 가장 짧아지는 정류장을 고른다."""
        steps = [candidates(name) for name in names]
        cost = [{c: (0, None) for c in steps[0]}]
        for step in steps[1:]:
            cost.append({
                c: min(((cost[-1][p][0] + distance(p, c) ** 1.15, p) for p in cost[-1]),
                       key=lambda x: x[0]) for c in step
            })
        at = min(cost[-1], key=lambda c: cost[-1][c][0])
        found = [at]
        for step in reversed(cost[1:]):
            at = step[at][1]
            found.append(at)
        return unrepeated(found[::-1])

    def opposite(sequence):
        """돌아오는 방향. 이름이 같은 맞은편 정류장에 선다고 본다."""
        back = []
        for i in reversed(sequence):
            across = [o for o in similar[base_name(stops[i]['name'])]
                      if o != i and distance(i, o) < 0.45]
            back.append(min(across, key=lambda o: distance(i, o)) if across else i)
        return unrepeated(back)

    lines = json.load(open(HERE / 'lines.json', encoding='utf-8'))
    for line in lines:
        line['f'] = locate(line['stops'])
        line['b'] = opposite(line['f'])

    # 212번과 232번이 정류장 없이 지나는 5.16도로와 비자림로
    route281 = next(line['f'] for line in lines if line['number'] == '281')

    def index_of(sequence, prefix):
        return next(i for i, s in enumerate(sequence) if stops[s]['name'].startswith(prefix))

    mountain = [point[s] for s in route281[index_of(route281, '남국사'):index_of(route281, '교래입구')]]
    mountain += [(33.4175, 126.6085), (33.419136, 126.617165), (33.4262, 126.6365), (33.43, 126.653)]
    for line in lines:
        line['shape'] = ([index_of(line['f'], '죽성마을'), mountain]
                         if line['number'] in ('212', '232') else None)

    roads = []
    drawn = set()

    def is_beside(a, b):
        """이미 그린 길과 나란해서 지도에 두 줄로 보이는 구간인지."""
        ends = [km[a], ((km[a][0] + km[b][0]) / 2, (km[a][1] + km[b][1]) / 2), km[b]]
        return all(any(distance_to(p, km[c], km[d]) < 0.12 for c, d in drawn) for p in ends)

    # 큰길을 먼저 그려야 같은 길을 다니는 다른 노선에 가려지지 않는다
    for line in sorted(lines, key=lambda line: line['number'] not in BIG_ROADS):
        if 'follows' in line:
            continue
        rank = 2 if line['number'] in BIG_ROADS else 1
        road = []
        added = []
        for i, (a, b) in enumerate(zip(line['f'], line['f'][1:])):
            hidden = line['shape'] and line['shape'][0] == i
            piece = mountain[-4:] + [point[b]] if hidden else [point[a], point[b]]
            pair = (min(a, b), max(a, b))
            skipped = pair in drawn or is_beside(a, b)
            if skipped or (road and road[-1] != piece[0]):
                if road:
                    roads.append([rank, road])
                road = []
            if not skipped:
                added.append(pair)
                road = road + piece[1:] if road else piece
        if road:
            roads.append([rank, road])
        drawn.update(added)

    base = json.load(open(HERE / 'base_map.json'))
    used = sorted({s for line in lines for s in line['f'] + line['b']})
    number = {s: i for i, s in enumerate(used)}

    def packed(p):
        return [round((p[0] - 33) * 1e5), round((p[1] - 126) * 1e5)]

    data = {
        # 정류장: 이름, TAGO 정류소 번호에서 JEB를 뺀 것, 위도, 경도
        'stops': [[shown_name(stops[s]['name']), int(stops[s]['stop_id'][3:]), *packed(point[s])] for s in used],
        'lines': [{
            # 도는 방향마다 번호가 다른 순환버스도 있다
            'no': [line['number'], line.get('returning', line['number'])],
            'kind': line['kind'],
            'to': [line['forward'], line['backward']],
            'headway': line['headway'],
            'stops': [[number[s] for s in line['f']], [number[s] for s in line['b']]],
            **({'follows': line['follows']} if 'follows' in line else {}),
            **({'shape': [line['shape'][0], [packed(p) for p in line['shape'][1]]]} if line['shape'] else {}),
        } for line in lines],
        'roads': [[rank, [packed(p) for p in road]] for rank, road in roads]
                 + [[road[0], [packed(p) for p in road[1:]]] for road in base['roads']],
        'coast': [[packed((lat, lng)) for lng, lat in base[key]] for key in ('coast', 'udo')],
    }
    text = json.dumps(data, ensure_ascii=False, separators=(',', ':'))
    # 고친 노선만 변경 내용에 보이도록 노선마다 줄을 바꾼다
    text = text.replace('},{"no"', '},\n{"no"').replace(',"lines"', ',\n"lines"').replace(',"roads"', ',\n"roads"')
    OUT.write_text(
        '// tool/jeju_bus/build_data.py가 만든 파일. 직접 고치지 않는다.\n'
        '//\n'
        '// 정류장 위치: 국토교통부 전국 버스정류장 위치정보(2026-11-09 수집, 이용허락범위 제한 없음)\n'
        '\n'
        f"const jejuBusData = r'''\n{text}\n''';\n", encoding='utf-8')
    print(f'정류장 {len(used)}개, 노선 {len(lines)}개, {OUT.stat().st_size // 1024}KB')


def unrepeated(items):
    return [x for i, x in enumerate(items) if i == 0 or x != items[i - 1]]


if __name__ == '__main__':
    main(sys.argv[1])
