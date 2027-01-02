
/* JengaEdu V13.1 — timetable operations + fair duty roster */
(function(){
  if(typeof db==="undefined") return;
  // Defensive initialisation: older school workspaces may not yet contain
  // settings or the newer duty-roster fields. Never let a missing optional
  // object prevent the Duty Roster page from opening.
  db.settings=db.settings&&typeof db.settings==="object"?db.settings:{};
  if(!db.settings.term) db.settings.term="Term 1";
  if(!db.settings.year) db.settings.year=new Date().getFullYear();
  db.dutyRosters=Array.isArray(db.dutyRosters)?db.dutyRosters.filter(r=>r&&typeof r==="object"):[];
  db.dutyEligibility=db.dutyEligibility&&typeof db.dutyEligibility==="object"?db.dutyEligibility:{};
  db.dutySettings=db.dutySettings&&typeof db.dutySettings==="object"?db.dutySettings:{};
  db.schoolControls=db.schoolControls&&typeof db.schoolControls==="object"?db.schoolControls:{};
  db.schoolControls.timetable=db.schoolControls.timetable||{};

  const oldTimetable=window.Timetable;
  window.Timetable=function(){
    oldTimetable();
    const host=document.querySelector("#content .timetable-page");
    if(!host || document.getElementById("jdu-timetable-config")) return;
    const sections=["ECDE","Lower Primary","Upper Primary","Junior","Senior Secondary"];
    const sec=document.getElementById("f_ts")?.value||"Senior Secondary";
    const cfg=db.schoolControls.timetable[sec]||{};
    const days=["Monday","Tuesday","Wednesday","Thursday","Friday","Saturday","Sunday"];
    const selected=Array.isArray(cfg.operatingDays)?cfg.operatingDays:["Monday","Tuesday","Wednesday","Thursday","Friday"];
    const breaks=Array.isArray(cfg.breakPeriods)?cfg.breakPeriods:[["10:00","10:30"],["11:50","12:00"]];
    const preps=Array.isArray(cfg.prepPeriods)?cfg.prepPeriods:[];
    const activities=Array.isArray(cfg.activityPeriods)?cfg.activityPeriods:[];
    const row=(a)=>a.map((x,i)=>`<div class="jdu-period-row"><input type="time" value="${x[0]||"10:00"}" aria-label="Start time"><input type="time" value="${x[1]||"10:30"}" aria-label="End time"><button type="button" class="light" onclick="this.parentElement.remove()">Remove</button></div>`).join("");
    host.insertAdjacentHTML("beforeend",`<section class="card jdu-config" id="jdu-timetable-config">
      <div class="pagehero"><div><h2>⚙️ School timetable settings</h2><p>Settings are saved independently for this school's selected section.</p></div><span class="badge">School-specific</span></div>
      <div class="formgrid">
        <div class="field"><label>Opening time</label><input id="jdu-start" type="time" value="${cfg.startTime||"08:00"}"></div>
        <div class="field"><label>Closing time</label><input id="jdu-end" type="time" value="${cfg.endTime||"15:30"}"></div>
        <div class="field"><label>Lesson duration (minutes)</label><input id="jdu-duration" type="number" min="10" max="180" step="5" value="${Number(cfg.lessonDuration)||40}"></div>
        <div class="field"><label>Day schedule</label><span class="small">Select the days this section operates.</span><div class="jdu-days">${days.map(d=>`<label><input type="checkbox" value="${d}" ${selected.includes(d)?"checked":""}> ${d}</label>`).join("")}</div></div>
      </div>
      <h3>Breaks</h3><p class="small">Add one, two, three or more breaks. They are treated as unavailable lesson time.</p><div id="jdu-breaks">${row(breaks)}</div><button type="button" class="light" onclick="jduAddPeriod('jdu-breaks')">＋ Add break</button>
      <h3 style="margin-top:18px">Preps / supervised study</h3><p class="small">Add morning, afternoon, evening, night or weekend prep sessions.</p><div id="jdu-preps">${row(preps)}</div><button type="button" class="light" onclick="jduAddPeriod('jdu-preps')">＋ Add prep period</button>
      <h3 style="margin-top:18px">Other activities</h3><div id="jdu-activities">${row(activities)}</div><button type="button" class="light" onclick="jduAddPeriod('jdu-activities')">＋ Add activity</button>
      <div class="toolbar" style="margin-top:16px"><button class="success" type="button" onclick="jduSaveTimetableConfig()">Save section timetable settings</button><span class="small">Different sections can have different operating days, lesson duration, breaks and prep periods.</span></div>
    </section>`);
  };
  window.jduAddPeriod=function(id){
    const el=document.getElementById(id);if(!el)return;
    el.insertAdjacentHTML("beforeend",`<div class="jdu-period-row"><input type="time" value="10:00" aria-label="Start time"><input type="time" value="10:30" aria-label="End time"><button type="button" class="light" onclick="this.parentElement.remove()">Remove</button></div>`);
  };
  window.jduSaveTimetableConfig=async function(){
    const sec=document.getElementById("f_ts")?.value||"Senior Secondary";
    const days=[...document.querySelectorAll("#jdu-timetable-config .jdu-days input:checked")].map(x=>x.value);
    if(!days.length){toast("Select at least one operating day.");return;}
    const read=id=>[...document.querySelectorAll(`#${id} .jdu-period-row`)].map(r=>[r.children[0].value,r.children[1].value]).filter(x=>x[0]&&x[1]&&x[0]<x[1]);
    const startTime=document.getElementById("jdu-start").value,endTime=document.getElementById("jdu-end").value,duration=Number(document.getElementById("jdu-duration").value);
    if(!startTime||!endTime||startTime>=endTime||!Number.isFinite(duration)||duration<10||duration>180){toast("Check opening, closing and lesson duration.");return;}
    const breakPeriods=read("jdu-breaks"),prepPeriods=read("jdu-preps"),activityPeriods=read("jdu-activities");
    const blocked=[...breakPeriods,...prepPeriods,...activityPeriods].map(x=>[x[0],x[1]]);
    const toMin=x=>{const [h,m]=x.split(":").map(Number);return h*60+m;};
    const toTime=n=>String(Math.floor(n/60)).padStart(2,"0")+":"+String(n%60).padStart(2,"0");
    const slots=[];let cursor=toMin(startTime),finish=toMin(endTime),guard=0;
    while(cursor+duration<=finish&&guard++<100){const end=cursor+duration;const clash=blocked.some(b=>cursor<toMin(b[1])&&end>toMin(b[0]));if(!clash)slots.push(`${toTime(cursor)}–${toTime(end)}`);cursor=end;}
    if(!slots.length){toast("These settings leave no lesson periods. Shorten breaks/preps or extend the school day.");return;}
    db.schoolControls.timetable[sec]={...(db.schoolControls.timetable[sec]||{}),startTime,endTime,lessonDuration:duration,operatingDays:days,breakPeriods,prepPeriods,activityPeriods,slots,updatedAt:new Date().toISOString()};
    const ok=await save();if(ok!==true){toast("Settings were not confirmed as saved. Please retry.");return;}
    if(typeof audit==="function")audit(`Timetable settings updated for ${sec}`);
    toast(`${sec} timetable settings saved.`);
  };

  // save() can return false when the cloud sync fails even though its local
  // snapshot was written successfully. Verify the actual local record before
  // rolling back a generated roster or approval.
  async function saveDutyRecord(recordId){
    const cloudSaved=await save();
    if(cloudSaved===true)return "cloud";
    try{
      const local=JSON.parse(localStorage.getItem("jengaedu_sms_v1")||"null");
      const saved=Array.isArray(local?.dutyRosters)&&local.dutyRosters.some(r=>String(r?.id)===String(recordId));
      if(saved){
        try{localStorage.setItem("jengaedu_sync_pending","true");}catch(e){}
        return "local";
      }
    }catch(error){console.warn("Could not verify locally saved duty roster",error);}
    return false;
  }
  function dutySaveNotice(result,successText){
    if(result==="cloud")toast(successText);
    else if(result==="local")toast(successText+" Saved on this device; cloud synchronisation is pending.");
  }
  function dutyRoleAllowed(){return ["school_admin","headteacher","deputy_headteacher"].includes(String(cloudStaffRole||"").toLowerCase());}
  function teacherKey(t){return String(t?.id||t?.name||"");}
  function dutyCount(tid,period){return db.dutyRosters.filter(r=>r.status!=="cancelled"&&(r.assignments||[]).some(a=>String(a.teacherId)===String(tid))&&(!period||r.term===period.term&&String(r.year)===String(period.year))).length;}
  function rosterTeacherEligible(tid,category){const v=db.dutyEligibility[category]||{};return v[tid]!==false;}
  function ensureDutyRosterState(){
    // The active school workspace can be replaced after this script loads.
    // Rebuild optional duty-roster containers every time the page is opened.
    if(typeof db!=="object" || !db) throw new Error("The active school workspace is not ready. Switch to a school workspace and try again.");
    db.settings=db.settings&&typeof db.settings==="object"?db.settings:{};
    if(!db.settings.term) db.settings.term="Term 1";
    if(!db.settings.year) db.settings.year=new Date().getFullYear();
    db.teachers=Array.isArray(db.teachers)?db.teachers:[];
    db.dutyRosters=Array.isArray(db.dutyRosters)?db.dutyRosters.filter(r=>r&&typeof r==="object"):[];
    db.dutyEligibility=db.dutyEligibility&&typeof db.dutyEligibility==="object"?db.dutyEligibility:{};
    db.dutySettings=db.dutySettings&&typeof db.dutySettings==="object"?db.dutySettings:{};
  }
  window.DutyRoster=function(){
    ensureDutyRosterState();
    const teachers=(Array.isArray(db.teachers)?db.teachers:[]).filter(t=>t&&t.active!==false);
    const categories=["General weekly duty","Morning assembly","Evening preps","Saturday duty","Night supervision","Dining hall","Gate supervision","Compound supervision"];
    const category=db.dutySettings.category||categories[0];
    const eligible=teachers.filter(t=>rosterTeacherEligible(teacherKey(t),category));
    const period={term:db.settings.term,year:String(db.settings.year)};
    const history=teachers.map(t=>({t,n:dutyCount(teacherKey(t),period),all:dutyCount(teacherKey(t))})).sort((a,b)=>a.n-b.n||a.all-b.all);
    const rows=history.map(({t,n,all})=>`<tr><td><label><input type="checkbox" data-duty-teacher="${esc(teacherKey(t))}" ${rosterTeacherEligible(teacherKey(t),category)?"checked":""}> ${esc(t.name||"Unnamed teacher")}</label></td><td>${esc(t.gender||t.sex||"Not set")}</td><td>${esc(t.schoolSection||t.section||t.schoolLevel||t.level||t.department||"Not set")}</td><td>${n}</td><td>${all}</td><td>${esc(t.role||"")}</td></tr>`).join("");
    const saved=db.dutyRosters.filter(r=>String(r.year)===period.year&&r.term===period.term).sort((a,b)=>String(b.startDate||"").localeCompare(String(a.startDate||"")));
    document.getElementById("content").innerHTML=`<div class="pagehero"><div><span class="eyebrow">STAFF MANAGEMENT</span><h2>Duty Roster & Fair Rotation</h2><p>Select eligible staff, generate a balanced rotation, then obtain headteacher approval before parent publication. Each new week updates the fairness count to avoid repeatedly selecting the same teachers.</p></div><span class="badge bright">${eligible.length} eligible teachers</span></div>
    <div class="card"><div class="formgrid"><div class="field"><label>Duty category</label><select id="dr-category">${categories.map(x=>`<option ${x===category?"selected":""}>${x}</option>`).join("")}</select></div><div class="field"><label>First week date (automatically aligned Monday)</label><input id="dr-start" type="date" value="${(()=>{const d=new Date();return d.getFullYear()+"-"+String(d.getMonth()+1).padStart(2,"0")+"-"+String(d.getDate()).padStart(2,"0")})()}"></div><div class="field"><label>Number of weeks</label><input id="dr-weeks" type="number" min="1" max="52" value="13"></div><div class="field"><label>Teachers assigned per week (automatic)</label><input id="dr-count" type="number" readonly value="${Math.max(1,Math.ceil(eligible.length/13))}"><span class="small">Calculated from eligible teachers ÷ teaching weeks. You can change the number of weeks.</span></div></div>
    <h3>Choose eligible teachers</h3><p class="small">The deputy can save the selected list as the default for this duty category. Excluded teachers will not be selected by the generator.</p><div class="toolbar"><button type="button" class="light" onclick="jduSelectDuty(true)">Select all</button><button type="button" class="light" onclick="jduSelectDuty(false)">Clear selection</button><button type="button" class="light" onclick="jduSaveEligibility()">Save eligibility</button></div>
    <div class="tablewrap"><table class="table"><thead><tr><th>Eligible teacher</th><th>Gender</th><th>School section</th><th>Current term duties</th><th>All recorded duties</th><th>Role</th></tr></thead><tbody>${rows||'<tr><td colspan="4">No active teachers in the register.</td></tr>'}</tbody></table></div>
    <div class="toolbar"><button class="success" type="button" onclick="jduGenerateDutyRoster()">Generate fair roster</button><button class="light" type="button" onclick="jduApproveDutyRoster()">Approve internally</button><button class="success" type="button" onclick="jduPublishDutyRosterToParents()">Publish to Parents Website</button><button class="light" type="button" onclick="jduPrintDutyRoster()">Print / Download A4</button></div><div id="jdu-roster-preview"></div></div>
    <div class="card"><h3>Saved duty rosters · ${esc(period.term)} ${esc(period.year)}</h3><div class="tablewrap"><table class="table"><thead><tr><th>Week range</th><th>Duty</th><th>Weeks</th><th>Assignments</th><th>Status</th><th>Actions</th></tr></thead><tbody>${saved.map(r=>`<tr><td>${esc(r.startDate)} – ${esc(r.endDate||"")}</td><td>${esc(r.category)}</td><td>${r.weeks}</td><td>${(r.assignments||[]).length}</td><td>${esc(r.status||"Draft")}${r.parentPublishedAt?' · Published to parents':''}</td><td><div class="toolbar"><button type="button" class="light" onclick="jduViewRoster('${esc(r.id)}')">View</button>${r.status==='Published'||r.parentPublishedAt?`<button type="button" class="warning" onclick="jduUnpublishRoster('${esc(r.id)}')">Unpublish</button>`:''}<button type="button" class="danger" onclick="jduDeleteRoster('${esc(r.id)}')">Delete</button></div></td></tr>`).join("")||'<tr><td colspan="6">No duty rosters saved for this term.</td></tr>'}</tbody></table></div></div>`;
    document.getElementById("dr-category").addEventListener("change",()=>{ensureDutyRosterState();db.dutySettings.category=document.getElementById("dr-category").value;DutyRoster();});
    document.getElementById("dr-weeks").addEventListener("input",()=>{const w=Math.max(1,Number(document.getElementById("dr-weeks").value)||1);const n=Math.max(1,Math.ceil(eligible.length/w));document.getElementById("dr-count").value=n;});
  };
  window.jduSelectDuty=function(v){document.querySelectorAll("[data-duty-teacher]").forEach(x=>x.checked=!!v);};
  window.jduSaveEligibility=async function(){
    ensureDutyRosterState();
    if(!dutyRoleAllowed()){toast("Only the deputy headteacher, headteacher or school administrator can change duty eligibility.");return;}
    const category=document.getElementById("dr-category").value;db.dutyEligibility[category]={};
    document.querySelectorAll("[data-duty-teacher]").forEach(x=>db.dutyEligibility[category][x.dataset.dutyTeacher]=x.checked);
    db.dutySettings.category=category;const ok=await save();if(ok!==true){toast("Eligibility save was not confirmed.");return;}
    if(typeof audit==="function")audit(`Duty eligibility updated for ${category}`);
    toast("Duty eligibility saved.");DutyRoster();
  };
  window.jduGenerateDutyRoster=async function(){
    ensureDutyRosterState();
    if(!dutyRoleAllowed()){toast("Duty roster generation is restricted to the deputy, headteacher or school administrator.");return;}
    const category=document.getElementById("dr-category")?.value;
    const startInput=document.getElementById("dr-start")?.value;
    let weeks=Number(document.getElementById("dr-weeks")?.value||13);
    const requestedWeeks=Number(document.getElementById("dr-weeks")?.value||13);
    if(!category||!startInput||!/^\d{4}-\d{2}-\d{2}$/.test(startInput)){toast("Choose a valid first week date and duty category.");return;}
    if(!Number.isInteger(weeks)||weeks<1||weeks>52||!Number.isInteger(requestedWeeks)||requestedWeeks<1||requestedWeeks>52){toast("Teaching weeks must be between 1 and 52.");return;}
    const parseDate=value=>{const d=new Date(value+"T12:00:00");return Number.isNaN(d.getTime())?null:d;};
    const fmt=d=>[d.getFullYear(),String(d.getMonth()+1).padStart(2,"0"),String(d.getDate()).padStart(2,"0")].join("-");
    const first=parseDate(startInput);if(!first){toast("The roster start date is invalid.");return;}
    // Every duty week runs Monday through Friday; weekends are outside the assigned school-duty week.
    first.setDate(first.getDate()-((first.getDay()+6)%7));
    const settings=db.settings||{};
    const termStart=parseDate(settings.termStartDate||settings.termStart||"");
    const termEnd=parseDate(settings.termEndDate||settings.termEnd||"");
    weeks=requestedWeeks;
    if(termStart&&termEnd&&termEnd>=termStart){
      const monday=new Date(termStart);monday.setDate(monday.getDate()-((monday.getDay()+6)%7));
      const last=new Date(termEnd);last.setDate(last.getDate()-((last.getDay()+6)%7));
      if(first<monday) first.setTime(monday.getTime());
      if(first>last){toast("The selected date is outside the configured term dates.");return;}
      weeks=Math.floor((last-first)/604800000)+1;
    }
    const chosen=(Array.isArray(db.teachers)?db.teachers:[]).filter(t=>t&&t.active!==false&&teacherKey(t)&&rosterTeacherEligible(teacherKey(t),category));
    if(!chosen.length){toast("No eligible active teachers are available for this duty.");return;}
    const perWeek=Math.max(1,Math.ceil(chosen.length/weeks));
    const norm=v=>String(v||"").trim().toLowerCase();
    const gender=t=>{const v=norm(t.gender||t.sex);return /^(m|male|man)$/.test(v)?"Male":/^(f|female|woman)$/.test(v)?"Female":"Not specified";};
    const section=t=>{const v=norm(t.schoolSection||t.section||t.schoolLevel||t.level||t.department||t.role);if(/ecde|ecd|early childhood/.test(v))return "ECDE";if(/junior/.test(v))return "Junior";if(/senior|secondary/.test(v))return "Senior School";if(/primary/.test(v))return "Primary";return "Other / not specified";};
    const currentCounts=new Map(chosen.map(t=>[teacherKey(t),dutyCount(teacherKey(t),{term:db.settings.term,year:String(db.settings.year)})]));
    const totalCounts=new Map(chosen.map(t=>[teacherKey(t),dutyCount(teacherKey(t))]));
    const virtual=new Map(currentCounts), lastAssigned=new Map(chosen.map(t=>[teacherKey(t),-99]));
    const assignments=[]; let previous=[];
    for(let w=0;w<weeks;w++){
      const monday=new Date(first);monday.setDate(first.getDate()+w*7);
      const sunday=new Date(monday);sunday.setDate(monday.getDate()+4);
      const ranked=chosen.slice().sort((a,b)=>{
        const ka=teacherKey(a),kb=teacherKey(b);
        const score=t=>{
          const k=teacherKey(t),g=gender(t),sec=section(t);
          const sameGender=previous.filter(x=>x.gender===g&&g!=="Not specified").length;
          const sameSection=previous.filter(x=>x.schoolSection===sec&&sec!=="Other / not specified").length;
          return (virtual.get(k)||0)*100 + (totalCounts.get(k)||0)*5 + (lastAssigned.get(k)===w-1?35:0) + sameGender*7 + sameSection*6;
        };
        return score(a)-score(b)||String(a.name||"").localeCompare(String(b.name||""));
      });
      const picked=[], remaining=ranked.slice();
      while(picked.length<perWeek&&remaining.length){
        remaining.sort((a,b)=>{
          const score=t=>{
            const key=teacherKey(t),g=gender(t),sec=section(t);
            const genderPenalty=picked.filter(x=>x.gender===g&&g!=="Not specified").length;
            const sectionPenalty=picked.filter(x=>x.schoolSection===sec&&sec!=="Other / not specified").length;
            return (virtual.get(key)||0)*100+(totalCounts.get(key)||0)*5+(lastAssigned.get(key)===w-1?35:0)+genderPenalty*18+sectionPenalty*14;
          };
          return score(a)-score(b)||String(a.name||"").localeCompare(String(b.name||""));
        });
        const t=remaining.shift();picked.push({t,gender:gender(t),schoolSection:section(t)});
      }
      if(picked.length!==perWeek){toast("Unable to create unique teacher assignments for a week. Review the teacher register.");return;}
      previous=picked;
      picked.forEach(({t,gender:g,schoolSection:sec})=>{
        const key=teacherKey(t);
        assignments.push({week:w+1,weekStart:fmt(monday),weekEnd:fmt(sunday),date:`${fmt(monday)} to ${fmt(sunday)}`,teacherId:key,teacherName:String(t.name||t.fullName||"Unnamed teacher"),gender:g,schoolSection:sec,category,mondayAssembly:"Lead and supervise Monday morning assembly",fridayAssembly:"Lead and supervise Friday morning assembly",weeklyResponsibilities:["Morning arrival and punctuality supervision","Daily assembly and student line-up supervision","Break and lunch supervision","Classroom and compound cleanliness checks","Student welfare and discipline follow-up","Daily incident recording and handover"]});
        virtual.set(key,(virtual.get(key)||0)+1);totalCounts.set(key,(totalCounts.get(key)||0)+1);lastAssigned.set(key,w);
      });
    }
    const roster={id:typeof uid==="function"?uid("DR"):"DR"+Date.now(),schoolId:activeSchool?.id||null,year:String(db.settings.year),term:db.settings.term,category,startDate:fmt(first),endDate:assignments.length?assignments[assignments.length-1].weekEnd:fmt(first),weeks,teachersPerWeek:perWeek,assignments,status:"Draft",createdAt:new Date().toISOString(),createdBy:currentUser?.username||"staff",rotationRules:{weeklyRange:"Monday-Friday school week",teachersPerWeekRule:"ceil(eligibleTeachers/teachingWeeks)",balanceGender:true,balanceSchoolSections:true,assemblyDays:["Monday","Friday"]}};
    db.dutyRosters.unshift(roster);
    const saved=await saveDutyRecord(roster.id);
    if(!saved){db.dutyRosters=db.dutyRosters.filter(x=>x.id!==roster.id);toast("Roster could not be saved locally. Check device storage and try again.");return;}
    if(typeof audit==="function")audit(`Duty roster generated: ${category}, ${weeks} teaching week(s), ${perWeek} teacher(s) per week; Monday and Friday assemblies included`);
    const out=document.getElementById("jdu-roster-preview");if(out)out.innerHTML=jduRosterHTML(roster);
    dutySaveNotice(saved,"Full-term weekly duty roster generated and saved as a draft. Monday and Friday assemblies are included.");DutyRoster();
  };
  window.jduApproveDutyRoster=async function(){
    ensureDutyRosterState();
    if(!["school_admin","headteacher"].includes(String(cloudStaffRole||"").toLowerCase())){toast("Only the headteacher or school administrator can approve and publish a duty roster.");return;}
    const r=db.dutyRosters[0];if(!r){toast("Generate a duty roster first.");return;}
    if(r.status==="Published"){toast("This roster is already published.");return;}
    r.status="Approved";r.approvedAt=new Date().toISOString();r.approvedBy=currentUser?.username||"school administrator";
    const saved=await saveDutyRecord(r.id);if(!saved){r.status="Draft";toast("Approval could not be saved locally. Please retry.");return;}
    if(typeof audit==="function")audit(`Duty roster approved: ${r.category}`);
    dutySaveNotice(saved,"Duty roster approved. Publish it separately to the Parents Website when ready.");DutyRoster();
  };
  window.jduViewRoster=function(id){ensureDutyRosterState();const r=db.dutyRosters.find(x=>String(x.id)===String(id));if(!r)return toast("Duty roster not found.");const out=document.getElementById("jdu-roster-preview");if(out){out.innerHTML=jduRosterHTML(r);out.scrollIntoView({behavior:"smooth",block:"start"});}};
  window.jduUnpublishRoster=async function(id){ensureDutyRosterState();if(!dutyRoleAllowed())return toast("Only school leadership can unpublish a roster.");const r=db.dutyRosters.find(x=>String(x.id)===String(id));if(!r)return toast("Duty roster not found.");if(!r.parentPublishedAt&&r.status!=="Published")return toast("This roster is not marked as published.");if(!confirm("Unpublish this duty roster from the Parents Website? The saved school copy will remain."))return;if(!cloud||!activeSchool?.id)return toast("Connect to the school cloud to unpublish this roster.");const title=`Teachers' Duty Roster — ${r.term||""} ${r.year||""}`.trim();const {error}=await cloud.from("parent_portal_publications").update({is_published:false,unpublished_at:new Date().toISOString(),updated_at:new Date().toISOString(),updated_by:cloudUser?.id||null}).eq("school_id",activeSchool.id).eq("publication_type","duty_roster").eq("title",title);if(error)return toast("Could not unpublish roster: "+error.message);r.status="Approved";delete r.parentPublishedAt;const saved=await save();if(saved===false)return toast("Roster unpublished online, but local status sync needs retry.");if(typeof audit==="function")audit(`Duty roster unpublished: ${title}`);toast("Duty roster unpublished. The saved school copy remains available.");DutyRoster();};
  window.jduDeleteRoster=async function(id){ensureDutyRosterState();if(!dutyRoleAllowed())return toast("Only school leadership can delete a duty roster.");const r=db.dutyRosters.find(x=>String(x.id)===String(id));if(!r)return toast("Duty roster not found.");if(r.parentPublishedAt||r.status==="Published")return toast("Unpublish this roster first, then delete the saved copy.");if(!confirm(`Permanently delete the ${r.term||""} ${r.year||""} duty roster starting ${r.startDate||""}? This cannot be undone.`))return;const before=db.dutyRosters;db.dutyRosters=before.filter(x=>String(x.id)!==String(id));const saved=await save();if(saved===false){db.dutyRosters=before;return toast("Roster deletion could not be saved. Please retry.");}if(typeof audit==="function")audit(`Duty roster deleted: ${r.term} ${r.year}`);toast("Duty roster deleted.");DutyRoster();};
  window.jduRosterHTML=function(r){r=r&&typeof r==="object"?r:{};r.assignments=Array.isArray(r.assignments)?r.assignments:[];return `<div class="report jdu-print"><h2>${esc(db.settings?.school||"School")}</h2><h3>${esc(r.category)} duty roster</h3><p>${esc(r.term)} ${esc(r.year)} · Starting ${esc(r.startDate)}</p><table class="table"><thead><tr><th>Week</th><th>Monday – Friday</th><th>Teacher</th><th>Gender</th><th>Section</th><th>Weekly responsibilities</th><th>Monday assembly</th><th>Friday assembly</th></tr></thead><tbody>${r.assignments.map(a=>`<tr><td>${a.week}</td><td>${esc(a.weekStart||a.date)}${a.weekEnd?" – "+esc(a.weekEnd):""}</td><td>${esc(a.teacherName)}</td><td>${esc(a.gender||"Not specified")}</td><td>${esc(a.schoolSection||"Not specified")}</td><td>${esc(a.weeklyResponsibilities?.join("; ")||a.category)}</td><td>${esc(a.mondayAssembly||"Monday morning assembly supervision")}</td><td>${esc(a.fridayAssembly||"Friday morning assembly supervision")}</td></tr>`).join("")}</tbody></table></div>`;};
  window.jduPublishDutyRosterToParents=async function(){
    ensureDutyRosterState();
    try{
      const r=db.dutyRosters[0];
      if(!r){toast("Generate a duty roster first.");return;}
      if(r.status!=="Approved"&&r.status!=="Published"){toast("The headteacher must approve this roster before it can be published to parents.");return;}
      if(!Array.isArray(r.assignments)||!r.assignments.length){toast("The latest roster has no assignments to publish.");return;}
      if(typeof parentUpsertSchoolPublication!=="function"){toast("Parents Website publishing service is unavailable. Refresh the workspace and try again.");return;}
      const escText=v=>String(v??"").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
      const rows=r.assignments.map(a=>`<tr><td>${escText(a.week)}</td><td>${escText(a.weekStart||a.date)}${a.weekEnd?" – "+escText(a.weekEnd):""}</td><td>${escText(a.teacherName)}</td><td>${escText(a.gender||"Not specified")}</td><td>${escText(a.schoolSection||"Not specified")}</td><td>${escText((a.weeklyResponsibilities||[]).join("; ")||a.category||r.category||"General duty")}</td><td>${escText(a.mondayAssembly||"Monday morning assembly supervision")}</td><td>${escText(a.fridayAssembly||"Friday morning assembly supervision")}</td></tr>`).join("");
      const school=escText(db.settings?.school||activeSchool?.name||"School");
      const html=`<section><h2>${school}</h2><h3>OFFICIAL TEACHERS' DUTY ROSTER</h3><p>${escText(r.term||"")} ${escText(r.year||"")} · Starting ${escText(r.startDate||"")}</p><table><thead><tr><th>Week</th><th>Monday – Friday</th><th>Teacher</th><th>Gender</th><th>Section</th><th>Weekly responsibilities</th><th>Monday assembly</th><th>Friday assembly</th></tr></thead><tbody>${rows}</tbody></table></section>`;
      const publishedAt=new Date().toISOString();
      const ok=await parentUpsertSchoolPublication("duty_roster",`Teachers' Duty Roster — ${r.term||""} ${r.year||""}`.trim(),"Latest approved official teachers' weekly duty roster published by the school.",html,{roster_id:r.id,term:r.term,year:String(r.year),record_count:r.assignments.length,roster_format:"weekly",roster_created_at:r.createdAt||null,roster_published_at:publishedAt});
      if(ok===true){r.parentPublishedAt=publishedAt;r.status="Published";const saved=await save();if(saved===false)toast("Roster is live on the Parents Website, but the local published status needs a refresh.");else toast("Latest approved weekly duty roster published and verified on the Parents Website.");}
      else toast("The Parents Website did not confirm publication. Please try again.");
    }catch(error){
      console.error("Duty roster parent publishing error:",error);
      toast("Publishing failed: "+(error?.message||String(error)));
    }
  };
  window.jduPrintDutyRoster=function(){
    ensureDutyRosterState();const r=db.dutyRosters[0];if(!r){toast("Generate a duty roster first.");return;}const w=window.open("","_blank");if(!w){toast("Allow pop-ups to print the roster.");return;}w.document.write(`<html><head><title>Duty Roster</title><style>@page{size:A4 landscape;margin:10mm}body{font:10pt 'Times New Roman';padding:12px}h1,h2,h3{text-align:center}table{width:100%;border-collapse:collapse}td,th{border:1px solid #555;padding:6px}th{background:#e8efff}</style></head><body><h1>${esc(db.settings?.school||"School")}</h1><h2>${esc(r.category)} DUTY ROSTER</h2><p>${esc(r.term)} ${esc(r.year)} · Starting ${esc(r.startDate)}</p><table><tr><th>Week</th><th>Monday – Friday</th><th>Teacher</th><th>Gender</th><th>Section</th><th>Weekly responsibilities</th><th>Monday assembly</th><th>Friday assembly</th></tr>${r.assignments.map(a=>`<tr><td>${a.week}</td><td>${esc(a.weekStart||a.date)}${a.weekEnd?" – "+esc(a.weekEnd):""}</td><td>${esc(a.teacherName)}</td><td>${esc(a.gender||"Not specified")}</td><td>${esc(a.schoolSection||"Not specified")}</td><td>${esc(a.weeklyResponsibilities?.join("; ")||a.category)}</td><td>${esc(a.mondayAssembly||"Monday morning assembly supervision")}</td><td>${esc(a.fridayAssembly||"Friday morning assembly supervision")}</td></tr>`).join("")}</table><script>window.onload=()=>window.print()<\/script></body></html>`);w.document.close();};
  const originalShow=window.show;
  if(typeof originalShow==="function")window.show=function(page){
    if(page==="DutyRoster"){
      try{
        window.currentPage="DutyRoster";
        const title=document.getElementById("pageTitle");
        if(title)title.textContent="Duty Roster";
        document.querySelectorAll(".nav button").forEach(b=>b.classList.toggle("active",b.dataset.page==="DutyRoster"));
        const content=document.getElementById("content");
        if(!content)throw new Error("The workspace content area was not found.");
        if(typeof window.DutyRoster!=="function")throw new Error("The upgraded Duty Roster renderer did not load.");
        window.DutyRoster();
        window.scrollTo(0,0);
      }catch(error){
        console.error("Duty Roster navigation error:",error);
        if(typeof toast==="function")toast("Duty Roster could not open: "+(error&&error.message?error.message:String(error)));
      }
      return;
    }
    return originalShow.apply(this,arguments);
  };
})();
