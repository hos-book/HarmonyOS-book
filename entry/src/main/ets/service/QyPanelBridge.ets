export const QY_ORIGIN: string = 'https://qy-panel.invalid/';

export function qyBootstrap(initial: string, storage: string, config: string, handler: string, payload: string): string {
  const args = [initial, storage, config, handler, payload].map((s: string): string => JSON.stringify(s).replace(/</g, '\\u003c'));
  return '<script>(' + PANEL_BRIDGE + ')(' + args.join(',') + ')</script>';
}

const PANEL_BRIDGE: string = `function(initial,storage,config,handler,payload){
  const listeners=[];
  const kv=JSON.parse(storage), settings=JSON.parse(config);
  let back, installation;
  // 面板首屏可能重复调用刚执行过的入口。只在首屏复用一次同参数结果。
  let pendingInit = !!handler && initial !== 'null';
  window.addEventListener('load',()=>{pendingInit=false},{once:true});
  window.__qyReply=(error,raw)=>{
    if(!installation)return;
    const job=installation;
    installation=null;
    if(error)job.reject(new Error(error));
    else job.resolve(JSON.parse(raw));
  };
  async function send(op,args={}){
    const body=encodeURIComponent(JSON.stringify({op,...args}));
    if(op==='install')return new Promise((resolve,reject)=>{
      installation={resolve,reject};
      location.href='/__install?'+body;
    });
    const reply=await fetch('/__call?'+body,{cache:'no-store'});
    if(!reply.ok)throw new Error(await reply.text());
    return reply.json();
  }
  const persist=()=>send('storage',{value:JSON.stringify(kv)});
  const request=opts=>send('http',{request:opts});
  window.__qyBack=()=>!!(back&&back());
  window.qingye={
    initData:JSON.parse(initial),
    close:()=>send('close'),
    callPlugin:async(hook,data)=>{
      const value=JSON.stringify(data||{});
      if(pendingInit && hook===handler && value===payload){
        pendingInit=false;
        return JSON.parse(initial);
      }
      return send('call',{hook,value});
    },
    config:{get:async(k,d)=>settings[k]??d,set(k,v){settings[k]=v;return send('config',{value:JSON.stringify(settings)})}},
    kv:{get:async(k,d)=>kv[k]??d,set(k,v){kv[k]=v;return persist()},delete(k){delete kv[k];return persist()},keys:async()=>Object.keys(kv)},
    fs:{readText:path=>send('read',{value:path})},
    log:{info:console.info,warn:console.warn,error:console.error},
    http:{request,get:(url,opts)=>request({...opts,url,method:'GET'}),
      post:(url,body,opts)=>request({...opts,url,method:'POST',body})},
    invoke:(method,opts)=>method==='http.request'?request(opts):Promise.reject(new Error(method)),
    plugin:{getSummary:()=>send('summary'),onChange:fn=>listeners.push(fn),
      install:async opts=>{
        const result=await send('install',{value:opts.url});
        listeners.forEach(fn=>fn(result));return result;
      },openRoute:()=>send('plugins')},
    source:{getSummary:()=>send('sourceSummary'),openRoute:target=>send('sources',{value:target})},
    reader:{invalidateContent:()=>send('readerRefresh')},
    ui:{toast:msg=>send('toast',{value:String(msg)}),copyText:text=>send('copy',{value:String(text)}),onBack:fn=>{back=fn},
      openPanel:opts=>send('panel',{panel:{path:opts.panel,title:opts.title,handler:opts.handler},replace:opts.replace===true})}
  };
}`;
