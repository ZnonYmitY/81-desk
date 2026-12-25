import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { evergreen, freshNews, raceLines, rotation, eligible, withFreshLines, withExpressionDefaults } from "../Content/rotation.mjs";

const read = name => JSON.parse(readFileSync(new URL("../Content/" + name + ".json", import.meta.url)));
const quotes = read("quotes"), jokes = read("asides"), news = read("news");
const makeTime = ms => new Date(ms).toISOString();
const now = Date.parse("2026-12-24T08:20:00Z"), hour = 3600000;
const article = {dataset:"items", source_type:"media", published_at:makeTime(now-hour),
  url:"https://example.com/1", item_id:news[0].itemId, source:"Example"};
const build = (patch={}, extra={}) => freshNews({events:[{items:[{...article,...patch}],...extra}]},news,now);

test("Only traceable quotations, no attribution on fictional lines", () => {
  const rows = evergreen(quotes,jokes);
  assert.equal(rows.length,quotes.length+jokes.length);
  assert.equal(rows[0].text, "I understand that…");
  assert.equal(new Set(rows.map(r => r.id)).size, rows.length);
  for (const r of rows) assert.equal(Boolean(r.url),r.type==="quote");
  assert.deepEqual(evergreen([{...quotes[0],url:"javascript:void(0)"}],[]),[]);
  for (const r of news) {
    const [item] = build({item_id:r.itemId});
    assert.equal(item.detail,"");
    assert.ok(!r.aside);
    assert.equal(withFreshLines(evergreen([],jokes),[item]).filter(a=>a.story === r.id).length,1);
    assert.equal(item.text,r.voice); assert.match(item.text,/我/); assert.match(item.label,/转述/);
    assert.equal(item.url,r.url);
  }
});
test("A refresh cannot renew old items or expose fan posts, rumours or hidden rows", () => {
  for (const age of [72,90,-1]) assert.equal(build({published_at:makeTime(now-age*hour)}).length,0);
  for (const patch of [{category:"rumor"},{dataset:"social"},{source_type:"fan"},{item_id:"replaced"},{url:"data:text/plain,42"}]) assert.deepEqual(build(patch),[]);
  for (const patch of [{hidden:true},{review_needed:true},{hard_rule:{type:"session_result"}}]) assert.deepEqual(build({},patch),[]);
  assert.deepEqual(freshNews({events:[null,{}, {items:42}]},news,now),[]);
});
test("Duplicate coverage shows once, text-only news doesn't borrow a fan line",()=>{
  const e = {rule_id:"test",hot_word_zh:"新车发布",items:[{...article,item_id:"a"},{...article,item_id:"b",source:"Two"}]};
  const rows = freshNews({events:[e,e]},news,now);
  assert.equal(rows.length,1);
  assert.equal(rows[0].detail,"新车发布"); assert.match(rows[0].text,/我/);
  assert.ok(!rows[0].invented);
  assert.deepEqual(freshNews({events:[{...e,hot_word_zh:"签约传闻"}]},news,now),[]);
});
test("Age of the session is measured at the finish, not at fetch time",()=>{
  const r={session:"qualifying",session_ref:"test:qualifying",race_name_zh:"测试站",session_end:makeTime(now-hour),driver_number:81,status:"classified",position:3,provisional:false,source_url:"https://example.org/"};
  const lines=patch=>raceLines(null,{latest:{...r,...patch},result_available:true},now);
  assert.match(lines({})[0].detail,/P3$/);
  for(const patch of [{session_end:makeTime(now-24*hour)},{archive_only:true},{provisional:true},{dsq:true},{status:"dnf"},{position:0},{driver_number:4},{session:"practice_1"}]) assert.deepEqual(lines(patch),[]);
});
test("Weekend and race reminders use Beijing time and stop on schedule",()=>{
  const races=[{id:"x",name_zh:"测试站",weekend_start:makeTime(now+2*hour),sessions:{race:makeTime(now+60*hour)},official_url:"https://example.org"}];
  const at=t=>raceLines({races},null,t);
  assert.match(at(now)[0].text,/比赛周末/);
  assert.match(at(now)[0].detail,/18:20/);
  assert.equal(at(now+2*hour).length,0);
  assert.match(at(now+59*hour)[0].text,/正赛/);
  assert.equal(at(now+60*hour).length,0);
});
test("Rotate different categories, keep running offline and deliver results once",()=>{
  const r=rotation(), list=[...evergreen(quotes,jokes), ...build()];
  assert.deepEqual([1,2,3].map(()=>r.next(list,now).type),["quote","news","aside"]);
  const urgent={id:"qualifying",type:"news",priority:true,expires:now+hour};
  assert.equal(r.next([...list,urgent],now),urgent);
  assert.notEqual(r.next([...list,urgent],now),urgent);
  for(let i=0;i<16;i++)assert.notEqual(r.next(list,now+80*hour).type,"news");
  assert.equal(rotation().next([],now),null);
});
test("Time respects local midnight, and actions never leak into an automatic line",()=>{
  const r=rotation(), list=withFreshLines(evergreen([],jokes),[]);
  const night=list.find(x=>x.id==="aside/dark");
  assert.ok(eligible(night,now,"auto",23) && eligible(night,now,"auto",4));
  assert.ok(!eligible(night,now,"auto",5) && !eligible(night,now,"auto",12));
  for (const kind of ["drag","tap","dress","resize","return"]) {
    const pick=r.next(list,now,kind);
    assert.equal(pick.trigger,kind);
    assert.ok(!eligible(pick,now,"auto",19));
    assert.equal(pick.type,"aside");
  }
  for(let i=0;i<24;i++) assert.ok(!r.next(list,now,"auto",i)?.trigger);
  assert.equal(r.next(list,now,"other"),null);
});
test("Commentary inherits expiration, never a source link or quote label",()=>{
  const story=build()[0];
  const aside=withFreshLines(evergreen([],jokes), [story]).find(x=>x.story);
  assert.equal(aside.type,'aside');
  assert.equal(aside.url,null);
  assert.equal(aside.expires,story.expires);
  assert.ok(!eligible(aside,story.expires));
  assert.ok(!withFreshLines(evergreen([],jokes),[]).some(x=>x.story));
});
test("Rewrite subjects conservatively, keep other speakers' headlines intact",()=>{
  const make=(title)=>build({item_id:"new",source_type:"official"},{hot_word_zh:title})[0];
  assert.equal(make("皮亚斯特里完成测试").text,"我完成测试");
  assert.equal(make("车队谈皮亚斯特里的表现").detail,"车队谈皮亚斯特里的表现");
  const old=build()[0], r=rotation();
  for(let i=0;i<8;i++) assert.equal(r.request([old], now).id,old.id);
  assert.equal(r.request([old],old.expires),null);
});
test("Single clicks reach all shelves and the next click can respond to a wardrobe change",()=>{
  const list=withFreshLines(evergreen(quotes,jokes),build()),r=rotation();
  assert.deepEqual([1,2,3,4].map(()=>r.request(list,now,'tap',12).type),['quote','news','aside','aside']);
  assert.equal(r.request(list,now,'dress').trigger,'dress');
});
test("Every built-in line names a still portrait, with distinct choices inside the same shelf",()=>{
  const ids=new Set(["original","direct","smile","blank"]);
  for (const row of [...quotes,...jokes,...news]) assert.ok(ids.has(row.expression),row.id);
  const lines=evergreen(quotes,jokes);
  assert.deepEqual(new Set(lines.filter(r=>r.type==="aside").map(r=>r.expression)),ids);
  assert.equal(lines.find(r=>r.id==="aside/calm").expression,"blank");
  assert.equal(lines.find(r=>r.id==="aside/contact").expression,"direct");
  assert.equal(lines.find(r=>r.id==="quote/alpine").expression,"original");
  assert.equal(lines.find(r=>r.id==="quote/drink").expression,"smile");
  for(const row of news) assert.equal(build({item_id:row.itemId})[0].expression,row.expression);
  assert.equal(build({item_id:"new",source_type:"official",expression:"smile"},{hot_word_zh:"皮亚斯特里参加测试"})[0].expression,"direct");
});
test("Old local text keeps its wording, supports pack IDs and inherits only missing expressions",()=>{
  const old=[{id:"alpine",en:"Custom wording"},{id:"drink",expression:"my-portrait"},{id:"new",expression:12}];
  const loaded=withExpressionDefaults(old,quotes);
  assert.equal(loaded[0].en,"Custom wording");
  assert.equal(loaded[0].expression,"original");
  assert.equal(loaded[1].expression,"my-portrait");
  assert.equal(loaded[2].expression,undefined);
  assert.equal(old[0].expression,undefined);
  assert.equal(evergreen([],[{...jokes[0],expression:"../outside"}])[0].expression,"blank");
});
test("Race reminders and podium results use appropriate static portraits",()=>{
  const result=position=>raceLines(null,{result_available:true,latest:{
    driver_number:81,session:"race",session_ref:"123",race_name:"Test GP",session_end:makeTime(now-hour),
    status:"classified",provisional:false,source_url:"https://example.org/race",position}},now)[0];
  for(const position of [1,2,3]) assert.equal(result(position).expression,"smile");
  assert.equal(result(4).expression,"direct");
  const race={name:"Test GP",sessions:{race:makeTime(now+hour)},official_url:"https://example.org"};
  assert.equal(raceLines({races:[race]},null,now)[0].expression,"direct");
});
