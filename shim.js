/* Kanethi on GitHub Pages — Supabase-backed stand-in for Claude's page storage.
   Exposes window.claude.use("db" | "assets") with the same small API the page uses. */
(function(){
 const cfg=window.KANETHI_CONFIG||{};
 const ready=!!(cfg.supabaseUrl&&cfg.supabaseAnonKey&&window.supabase);
 const sb=ready?window.supabase.createClient(cfg.supabaseUrl,cfg.supabaseAnonKey,{auth:{persistSession:true,detectSessionInUrl:true}}):null;
 window.KANETHI_SB=sb;
 const BUCKET="photos";
 window.KANETHI_ASSET_URL=id=>sb?sb.storage.from(BUCKET).getPublicUrl(id).data.publicUrl:"";
 const snapDoc=row=>({id:row?row.id:"",exists:!!row,data:()=>row?row.data:undefined,metadata:{fromCache:false,hasPendingWrites:false}});
 const split=p=>{const s=p.split("/");return{coll:s.slice(0,-1).join("/"),id:s[s.length-1]}};
 const err=e=>({code:"unavailable",message:String(e&&e.message||e)});
 let chan=0;
 function docRef(path){const{coll,id}=split(path);return{id,path,
  async get(){const{data,error}=await sb.from("kv").select("id,data").eq("path",path).maybeSingle();if(error)throw err(error);return snapDoc(data)},
  async set(obj){const{error}=await sb.from("kv").upsert({path,coll,id,data:obj,updated_at:new Date().toISOString()});if(error)throw err(error)},
  async update(obj){const cur=await this.get();await this.set({...(cur.data()||{}),...obj})},
  async delete(){const{error}=await sb.from("kv").delete().eq("path",path);if(error)throw err(error)},
  onSnapshot(next,onErr){let live=true;const load=async()=>{try{const s=await this.get();if(live)next(s)}catch(e){onErr&&onErr(e)}};load();
   const ch=sb.channel("d"+(chan++)).on("postgres_changes",{event:"*",schema:"public",table:"kv",filter:"path=eq."+path},load).subscribe();
   return()=>{live=false;sb.removeChannel(ch)}},
  collection(sub){return collRef(path+"/"+sub)}}}
 function collRef(coll){return{path:coll,
  doc(id){return docRef(coll+"/"+(id||crypto.randomUUID().replace(/-/g,"").slice(0,20)))},
  async add(obj){const r=this.doc();await r.set(obj);return r},
  async get(){const{data,error}=await sb.from("kv").select("id,data").eq("coll",coll);if(error)throw err(error);const docs=(data||[]).map(snapDoc);return{docs,size:docs.length,empty:!docs.length,metadata:{fromCache:false},docChanges:()=>[]}},
  onSnapshot(next,onErr){let live=true,t=0;const load=async()=>{try{const s=await this.get();if(live)next(s)}catch(e){onErr&&onErr(e)}};load();
   const ch=sb.channel("c"+(chan++)).on("postgres_changes",{event:"*",schema:"public",table:"kv",filter:"coll=eq."+coll},()=>{clearTimeout(t);t=setTimeout(load,120)}).subscribe();
   return()=>{live=false;sb.removeChannel(ch)}}}}
 const db={doc:docRef,collection:collRef};
 const assets={async upload(file){const ext=(file.name||"").split(".").pop().toLowerCase().replace(/[^a-z0-9]/g,"")||"jpg";
   const id=crypto.randomUUID()+"."+ext;const{error}=await sb.storage.from(BUCKET).upload(id,file,{contentType:file.type||"image/jpeg",upsert:false});if(error)throw err(error);
   return{id,url:window.KANETHI_ASSET_URL(id),sizeBytes:file.size,contentType:file.type}}};
 let authed=null;
 const whenAuthed=new Promise(res=>{authed=res});
 window.claude={use:async name=>{if(!sb)return null;await whenAuthed;return name==="db"?db:name==="assets"?assets:null}};
 // ---------- secret-code gate (no email sign-in) ----------
 // Each phone gets a silent anonymous session; typing the shared code once adds it to the members list.
 const isMember=async()=>{const{data,error}=await sb.rpc("kanethi_is_member");return !error&&data===true};
 function gate(){const g=document.getElementById("login");if(!sb){g.querySelector("p").textContent="Kanethi isn't connected to its database yet.";g.hidden=false;return}
  sb.auth.getSession().then(async({data})=>{if(data.session&&await isMember())ok();else g.hidden=false})}
 let done=false;function ok(){if(done)return;done=true;document.getElementById("login").hidden=true;authed()}
 document.addEventListener("DOMContentLoaded",()=>{gate();
  document.getElementById("loginForm").addEventListener("submit",async e=>{e.preventDefault();const code=document.getElementById("loginCode").value.trim();const msg=document.getElementById("loginMsg");
   msg.textContent="Checking…";
   let{data:{session}}=await sb.auth.getSession();
   if(!session){const r=await sb.auth.signInAnonymously();if(r.error){msg.textContent="Couldn't connect: "+r.error.message;return}}
   const{data,error}=await sb.rpc("kanethi_join",{code});
   if(error){msg.textContent="Couldn't check the code: "+error.message;return}
   if(data===true){msg.textContent="";ok()}else{msg.textContent="That code isn't right. Try again.";document.getElementById("loginCode").select()}})});
 window.KANETHI_SIGNOUT=async()=>{if(sb){await sb.auth.signOut();location.reload()}};
})();
