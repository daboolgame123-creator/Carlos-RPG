import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {boundedPan, events, height, paths, placeById, places, previewRoute, start, width} from '../map.mjs';

test('the atlas and fog match the authored map and routes connect their geographic endpoints', async () => {
  for (const [name, alpha] of [['atlas',2],['fog',6]]) {
    const png = await readFile(new URL('../assets/' + name + '.png',import.meta.url));
    assert.equal(png.toString('ascii',1,4), 'PNG');
    assert.equal(png.readUInt32BE(16),width);
    assert.equal(png.readUInt32BE(20),height);
    assert.equal(png[25],alpha);
  }
  assert.equal(placeById.size, places.length);
  assert.ok(['safa','saru','glade','ruins'].every(id => placeById.get(id).known));
  for (const edge of paths) {
    const from = placeById.get(edge.from);
    const to = placeById.get(edge.to);
    assert.ok(from.known && to.known);
    assert.deepEqual(edge.points[0],[from.x,from.y]);
    assert.deepEqual(edge.points.at(-1),[to.x,to.y]);
    assert.ok(edge.points.every(([x,y]) => x >= 0 && x < width && y >= 0 && y < height));
  }
  for (const event of events) assert.ok(placeById.get(event.place).known);
});

test('all three methods offer distinct prices and durations on the safe southern road', () => {
  const expected = {walk:[310,0],horse:[181,5],caravan:[243,8]};
  for (const [mode,bill] of Object.entries(expected)) {
    const route = previewRoute(start,'saru',mode,true);
    assert.deepEqual(route.stops,[start,'ford','saru']);
    assert.deepEqual([route.minutes,route.cost],bill);
    assert.equal(route.danger,false);
  }
});

test('the faster mountain pass is marked dangerous, with oriented paths in both directions', () => {
  const direct = previewRoute(start,'saru','walk');
  assert.deepEqual(direct.stops,[start,'pass','saru']);
  assert.equal(direct.minutes,230);
  assert.equal(direct.danger,true);
  const reverse = previewRoute('saru',start,'walk');
  assert.equal(reverse.minutes,direct.minutes);
  assert.deepEqual(reverse.legs[0].points,[...direct.legs[1].points].reverse());
});

test('only known destinations and permitted road methods can be previewed', () => {
  assert.equal(previewRoute(start,'unknown','walk'),null);
  assert.ok(previewRoute(start,'ruins','walk'));
  assert.equal(previewRoute(start,'ruins','walk',true),null);
  assert.equal(previewRoute(start,'ruins','horse'),null);
  assert.equal(previewRoute(start,'glade','caravan'),null);
  assert.equal(previewRoute(start,'saru','toString'),null);
  assert.deepEqual(previewRoute(start,start,'horse'),{minutes:0,cost:0,danger:false,stops:[start],legs:[]});
});

test('the camera centers fitted artwork and clamps movement at each zoomed edge', () => {
  assert.deepEqual(boundedPan(100,-100,.5,330,220),{x:25,y:18});
  assert.deepEqual(boundedPan(125,125,2,700,550),{x:0,y:0});
  assert.deepEqual(boundedPan(-880,-900,2,700,550),{x:-420,y:-186});
  assert.deepEqual(boundedPan(-120,-70,2,700,550),{x:-120,y:-70});
});
