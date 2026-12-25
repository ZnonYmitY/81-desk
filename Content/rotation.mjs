const hour = 3600000;
const validText = (x, limit) => typeof x === "string" && x.trim() && x.length <= limit;
const rows = xs => Array.isArray(xs) ? xs : [];
function safeLink(value) {
  if (typeof value !== "string" || !value.startsWith("https://")) return false;
  try {
    if (typeof URL === "undefined") return nativeSafeLink(value);
    const url = new URL(value);
    return url.protocol === "https:" && !url.username && !url.password;
  } catch { return false; }
}

const beijing = new Intl.DateTimeFormat("zh-CN", {
  timeZone: "Asia/Shanghai", month: "2-digit", day: "2-digit"
});
const clock = new Intl.DateTimeFormat("zh-CN", {
  timeZone: "Asia/Shanghai", hour: "2-digit", minute: "2-digit", hourCycle: "h23"
});
const shortDate = ts => beijing.format(ts).replace("/", ".");

// Only a local content row can request an expression. Never trust remote feed fields for this.
const expressionID = value => typeof value === "string" && /^[a-z0-9][a-z0-9_-]{0,47}$/.test(value) ? value : null;
export function withExpressionDefaults(entries, builtins) {
  const defaults = new Map(rows(builtins).map(r => [r.id, r.expression]));
  return rows(entries).map(row => ({ ...row,
    expression: expressionID(row.expression) || defaults.get(row.id) }));
}

export function evergreen(quotes, asides) {
  const lines = [];
  for (const [type, entries] of [["quote", quotes], ["aside", asides]]) {
    for (const row of rows(entries)) {
      if (!row?.id || !validText(row.en, 85) || !validText(row.zh, 42)) continue;
      if (type === "quote" && (!safeLink(row.url) || !validText(row.context, 22))) continue;
      lines.push({ id: type + "/" + row.id, type, text: row.en, detail: row.zh,
        label: type === "quote" ? "原话节选" : "原创演绎",
        expression: expressionID(row.expression) || (type === "quote" ? "direct" : "blank"),
        context: row.context || "冷幽默",
        hours: type === "aside" ? row.hours : undefined,
        trigger: type === "aside" ? row.trigger : undefined,
        story: type === "aside" ? row.story : undefined,
        url: type === "quote" ? row.url : null });
    }
  }
  return lines;
}

// Curated lines follow the exact article, never a recycled rank or event ID.
// Only rewrite an unambiguous subject. Otherwise keep the sourced title separate.
function reportedVoice(copy, fact) {
  if (validText(copy?.voice, 48) && copy.voice.includes("我")) return [copy.voice, ""];
  const subject = /^(?:奥斯卡[·・ ]?皮亚斯特里|皮亚斯特里|Oscar Piastri|Oscar|Piastri|奥斯卡)\s*(?=晒|在|分享|谈|回顾|参加|获得|拿下|完成|出席|公布|发布|宣布|回应|赢得)/i;
  if (subject.test(fact)) return [fact.replace(subject, "我"), ""];
  return ["最近有篇关于我的报道。", fact];
}
export function freshNews(hot, curated, now) {
  const lines = [];
  const seen = new Set();
  for (const event of rows(hot?.events)) {
    if (!event || event.hidden || event.review_needed || event.hard_rule || event.override?.hidden) continue;
    const articles = rows(event.items).filter(item => item?.dataset === "items" &&
      ["official", "media"].includes(item.source_type) && item.item_id && safeLink(item.url) &&
      item.category !== "rumor" && Date.parse(item.published_at) <= now &&
      now - Date.parse(item.published_at) < 72 * hour);
    if (!articles.length) continue;
    const copy = rows(curated).find(x => x && articles.some(a => x.itemId === a.item_id));
    const article = copy ? articles.find(a => a.item_id === copy.itemId) : articles[0];
    const fact = copy ? copy.fact : event.hot_word_zh;
    if (!validText(fact, 44) || seen.has(fact)) continue;
    if (!copy) {
      const official = articles.some(a => a.source_type === "official");
      const outlets = new Set(articles.map(a => a.source).filter(Boolean));
      if (!official && (outlets.size < 2 || !event.rule_id)) continue;
      if (/传闻|据传|建议|可能|猜测|签约|爆料|或将|待补充|…|\.\.\.|\?|？|rumou?r|could|should|would/i.test(fact + " " + (event.hot_word_en || ""))) continue;
    }
    const at = Date.parse(article.published_at);
    const url = copy ? copy.url : article.url;
    const source = copy ? copy.source : article.source;
    if (!safeLink(url) || !validText(source, 25)) continue;
    seen.add(fact);
    const [text, detail] = reportedVoice(copy, fact);
    lines.push({ id: "news/" + article.item_id, type: "news", label: "新闻转述 · " + shortDate(at),
      text, detail, storyId: copy?.id, context: source, url,
      expression: expressionID(copy?.expression) || "direct",
      expires: at + 72 * hour });
  }
  return lines;
}

export function raceLines(calendar, results, now) {
  const lines = [];
  const latest = results?.latest;
  const end = Date.parse(latest?.session_end);
  const sessions = { qualifying:"排位赛", sprint:"冲刺赛", race:"正赛" };
  const session = Object.hasOwn(sessions, latest?.session) && sessions[latest.session];
  if (results?.result_available === true && latest?.driver_number === 81 && session &&
      !latest.archive_only && latest.provisional === false && latest.status === "classified" &&
      !latest.dsq && !latest.dns && !latest.dnf &&
      Number.isInteger(latest.position) && latest.position > 0 && latest.position <= 22 &&
      end <= now && now - end < 24 * hour && safeLink(latest.source_url)) {
    lines.push({ id: "result/" + latest.session_ref, type:"news", label:"赛果转述 · " + shortDate(end),
      text: (latest.race_name_zh || latest.race_name) + session + "，我排在第 " + latest.position + " 位。",
      detail: "P" + latest.position, context:latest.source || "赛果来源",
      expression: latest.position <= 3 ? "smile" : "direct",
      url:latest.source_url, expires:end + 24 * hour, priority:true });
  }
  for (const race of rows(calendar?.races)) {
    if (!race || !safeLink(race.official_url)) continue;
    const name = race.name_zh || race.name;
    const weekend = Date.parse(race.weekend_start);
    const events = Object.entries(sessions)
      .map(([id, label]) => ({id, label, at: Date.parse(race.sessions?.[id])}))
      .filter(row => row.at > now && row.at - now <= hour)
      .sort((a,b) => a.at - b.at);
    const next = events[0] || (weekend > now && weekend - now <= 24 * hour &&
      {id:"weekend",label:"比赛周末开始",at:weekend});
    if (!next) continue;
    lines.push({ id: "start/" + race.id + "/" + next.id, type:"news", label:"赛程提醒",
      text:next.id === "weekend" ? "我的下一个比赛周末在" + name + "。" : "我接下来要跑" + name + next.label + "。", detail:"北京时间 " + shortDate(next.at) + "  " + clock.format(next.at),
      url:race.official_url, context:"F1 赛历", expression:"direct", expires:next.at, priority:true });
    break;
  }
  return lines;
}

export function withFreshLines(fixed, fresh) {
  // A topical joke belongs to the original shelf, and expires with its story.
  const output = fixed.filter(row => !row.story);
  for (const row of fixed.filter(x => x.story)) {
    const story = fresh.find(e => e.storyId === row.story);
    if (story) output.push({...row, expires:story.expires});
  }
  return [...output, ...fresh];
}

export function eligible(row, now, trigger = "auto", localHour = new Date(now).getHours()) {
  if (row.expires && row.expires <= now) return false;
  if ((row.trigger || "auto") !== trigger) return false;
  if (!row.hours) return true;
  const [from, until] = row.hours;
  return from < until ? localHour >= from && localHour < until : localHour >= from || localHour < until;
}

export function rotation() {
  const order = ["quote","news","aside"];
  const history = new Map();
  let turn = 0, count = 0;
  function record(row) {
    if (row) history.set(row.id, ++count);
    return row;
  }
  function next(lines, now, trigger = "auto", localHour = new Date(now).getHours()) {
    const pool = lines.filter(row => eligible(row, now, trigger, localHour));
    if (trigger !== "auto") {
      const picks = pool.sort((a,b) => (history.get(a.id) || 0) - (history.get(b.id) || 0));
      return record(picks[0] || null);
    }
    const alert = pool.find(row => row.priority && !history.has(row.id));
    if (alert) return record(alert);
    for (let n = 0; n < order.length; n++) {
      const type = order[turn++ % order.length];
      const choices = pool.filter(row => row.type === type && !row.priority &&
        (!history.has(row.id) || (row.type === "news" ? count - history.get(row.id) >= 6 : count > history.get(row.id))));
      choices.sort((a,b) => (history.get(a.id) || 0) - (history.get(b.id) || 0));
      if (choices.length) {
        // Introduce a time-specific aside early, then mix in evergreen lines.
        const timely = choices.find(x => x.hours && !history.has(x.id));
        return record(timely || choices[0]);
      }
    }
    return null;
  }
  let taps = 0;
  // Called exclusively on a deliberate click. Keep action-specific remarks out of the news channel.
  function request(lines, now, action = "tap", localHour = new Date(now).getHours()) {
    if (action !== "tap") {
      const reaction = next(lines, now, action, localHour);
      if (reaction) return reaction;
    } else if (++taps % 4 === 0) {
      const joke = next(lines, now, "tap", localHour);
      if (joke) return joke;
    }
    const result = next(lines, now, "auto", localHour);
    if (result) return result;
    // A manual news request can revisit the least recently read current story.
    const current = lines.filter(l => eligible(l,now,"auto",localHour));
    current.sort((a,b) => (history.get(a.id) || 0) - (history.get(b.id) || 0));
    return record(current[0] || null);
  }
  return { next, record, request };
}
