/* Flickerz Nest support reply notifications — loaded on the main site. */
(() => {
  if (!window.supabase?.createClient) return;
  const client = window.supabase.createClient("https://ctbrfynxmgcyvsrdihfg.supabase.co", "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImN0YnJmeW54bWdjeXZzcmRpaGZnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTA1MzA4NzEsImV4cCI6MjEwNjEwNjg3MX0.zAtoKaymmXp9A2rA4NAf3QELlt8GZR4LExhACKIw2OA");
  const shown = new Set();
  let timer = null;
  const style = document.createElement("style");
  style.textContent = "#fzSupportNotice{position:fixed;z-index:99999;right:18px;bottom:calc(18px + env(safe-area-inset-bottom));width:min(360px,calc(100vw - 36px));padding:16px;border:1px solid #78343d;border-radius:15px;background:#21151a;color:#f7f3f4;box-shadow:0 18px 55px #000b;font:13px/1.5 system-ui,sans-serif;display:none}#fzSupportNotice.show{display:block;animation:fzSupportPop .22s ease}#fzSupportNotice b{display:block;font-size:12px;margin-bottom:5px}#fzSupportNotice p{margin:0 0 12px;color:#d8cbd0;font-size:12px}#fzSupportNotice a{display:inline-block;padding:8px 11px;border-radius:8px;background:#e50914;color:white;text-decoration:none;font-weight:700;font-size:11px}#fzSupportNotice button{float:right;border:0;background:transparent;color:#b9aeb2;cursor:pointer;font-size:11px}@keyframes fzSupportPop{from{opacity:0;transform:translateY(8px)}to{opacity:1;transform:none}}";
  document.head.appendChild(style);
  const box = document.createElement("aside");
  box.id = "fzSupportNotice";
  box.setAttribute("role","status");
  box.setAttribute("aria-live","polite");
  box.innerHTML = '<button type="button" aria-label="Dismiss">Dismiss ×</button><b>Flickerz Nest Support replied</b><p></p><a href="support.html">View support ticket</a>';
  document.body.appendChild(box);
  box.querySelector("button").addEventListener("click",()=>box.classList.remove("show"));
  async function check(){
    const {data:{session}} = await client.auth.getSession();
    if(!session?.user){if(timer){clearInterval(timer);timer=null;}return;}
    const {data:admin} = await client.rpc("is_admin");
    if(admin===true){if(timer){clearInterval(timer);timer=null;}return;}
    const {data,error} = await client.from("support_notifications")
      .select("id,ticket_id,body,created_at").is("read_at",null)
      .order("created_at",{ascending:false}).limit(10);
    if(error||!data?.length)return;
    const note=data.find(n=>!shown.has(n.id));
    if(!note)return;
    data.forEach(n=>shown.add(n.id));
    box.querySelector("p").textContent=note.body||"The support team has responded to your request.";
    box.querySelector("a").href="support.html?ticket="+encodeURIComponent(note.ticket_id);
    box.classList.add("show");
  }
  check().catch(()=>{});
  timer=setInterval(()=>check().catch(()=>{}),15000);
  document.addEventListener("visibilitychange",()=>{if(!document.hidden)check().catch(()=>{});});
})();