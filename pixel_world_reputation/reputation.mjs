import {levels, people, personById, regions, situations} from './people.mjs';

const situationById = new Map(situations.map(situation => [situation.id, situation]));

export function newSample() {
  return {
    day:1,
    people:Object.fromEntries(people.map(person => [person.id, {
      score:person.start,
      reason:person.start ? 'يعرفك من تعامل سابق سار على ما اتفقتما عليه.' : 'هذه أول مقابلة في المشهد.',
    }])),
    regions:Object.fromEntries(Object.keys(regions).map(id => [id, {
      support:0, concern:0, notes:[], wanted:null,
    }])),
    acted:new Set(),
    arrivals:[],
  };
}

export function standing(state, region) {
  const {support,concern} = state.regions[region];
  if (support && concern) return 'سمعة متباينة';
  if (support) return 'يذكرونك بالثقة';
  if (concern) return 'اسم تحت الحذر';
  return 'غير معروف على نطاق واسع';
}

export function encounter(state, id) {
  const person = personById.get(id);
  const {score,reason} = state.people[id];
  const localNotice = state.regions[person.region].wanted;
  const adjustments = [null,2,0,-1,-2];
  const index = score + 2;
  return {
    score, reason, label:levels[index],
    speech:person.lines[index],
    price:person.price && score > -2 ? person.price + adjustments[index] : null,
    work:score < 1 ? 'لا يعرض عليك عملًا الآن.' :
      localNotice ? 'يؤجّل عرض العمل حتى تراجع الحارس.' : person.work,
    cooperation:score === 2 ? person.help :
      score === 1 ? 'يوافق على التنسيق معك قبل الموعد.' : 'لم يتفق معك على مساعدة إضافية.',
  };
}

function markStanding(region, mark) {
  if (mark > 0) region.support += mark;
  if (mark < 0) region.concern -= mark;
}

function react(state, [id, delta, reason]) {
  const relation = state.people[id];
  const before = relation.score;
  relation.score = Math.max(-2, Math.min(2, before + delta));
  relation.reason = reason;
  return {id, before:levels[before + 2], after:levels[relation.score + 2], reason};
}

export function act(state, regionId, situationId) {
  const situation = situationById.get(situationId);
  if (!situation || situation.region !== regionId || state.acted.has(situationId)) return null;
  const region = state.regions[regionId];
  const otherRegion = Object.keys(regions).find(id => id !== regionId);
  const note = {
    day:state.day, origin:regionId, source:'شهادة محلية', title:situation.title, kind:situation.kind,
    text:situation.witness, responses:situation.local.map(reaction => react(state, reaction)),
  };
  region.notes.unshift(note);
  markStanding(region, situation.mark);
  if (situation.reward) region.wanted = {reward:situation.reward, contact:situation.contact, day:state.day};
  for (const [index, reaction] of situation.abroad.entries()) {
    state.arrivals.push({
      day:state.day + index + 1, origin:regionId, destination:otherRegion, situationId,
      reaction, confirming:index === situation.abroad.length - 1,
    });
  }
  state.acted.add(situationId);
  return note;
}

export function advanceDay(state) {
  state.day += 1;
  const visits = [];
  const later = [];
  for (const arrival of state.arrivals) {
    if (arrival.day > state.day) {
      later.push(arrival);
      continue;
    }
    const situation = situationById.get(arrival.situationId);
    const region = state.regions[arrival.destination];
    const response = react(state, arrival.reaction);
    const note = {
      day:state.day, origin:arrival.origin,
      source:arrival.confirming ? 'شهادة ثانية' : 'حديث مسافر',
      title:situation.title, text:situation.witness, kind:situation.kind, responses:[response],
    };
    region.notes.unshift(note);
    if (arrival.confirming) markStanding(region, situation.remoteMark);
    visits.push({destination:arrival.destination, note});
  }
  state.arrivals = later;
  return visits;
}
