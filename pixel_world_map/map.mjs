import map from './map-data.json' with {type:'json'};

export const {width, height, start, places, paths, events} = map;
export const placeById = new Map(places.map(place => [place.id, place]));
export const modes = {
  walk:{name:'سيرًا', factor:1, fee:0, segment:0},
  horse:{name:'بالخيل', factor:.58, fee:5, segment:0},
  caravan:{name:'مع القافلة', factor:.78, fee:0, segment:4},
};

export function previewRoute(from, to, mode, avoidDanger = false) {
  const method = modes[mode];
  if (!Object.hasOwn(modes, mode) || !placeById.get(from)?.known || !placeById.get(to)?.known) return null;
  if (from === to) return {minutes:0,cost:0,danger:false,stops:[from],legs:[]};
  // The prototype graph is tiny. Search its paths by duration without modifying destinations.
  const queue = [{minutes:0,cost:method.fee,danger:false,stops:[from],legs:[]}];
  const visited = new Set();
  while (queue.length) {
    queue.sort((a,b) => a.minutes - b.minutes);
    const route = queue.shift();
    const tail = route.stops.at(-1);
    if (tail === to) return route;
    if (visited.has(tail)) continue;
    visited.add(tail);
    for (const edge of paths) {
      if (!edge.modes.includes(mode) || (avoidDanger && edge.danger)) continue;
      const next = edge.from === tail ? edge.to : edge.to === tail ? edge.from : null;
      if (!next || visited.has(next)) continue;
      const points = edge.from === tail ? edge.points : [...edge.points].reverse();
      queue.push({
        minutes:route.minutes + Math.ceil(edge.minutes * method.factor),
        cost:route.cost + method.segment,
        danger:route.danger || edge.danger,
        stops:[...route.stops,next], legs:[...route.legs,{points,danger:edge.danger}],
      });
    }
  }
  return null;
}

export function boundedPan(x, y, scale, viewportWidth, viewportHeight) {
  const clampAxis = (value, art, available) => art <= available ? (available - art) / 2 :
    Math.max(available - art, Math.min(0, value));
  return {
    x:clampAxis(x,width * scale,viewportWidth), y:clampAxis(y,height * scale,viewportHeight),
  };
}
