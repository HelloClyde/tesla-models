const {chromium}=require('playwright-core'),assert=require('node:assert')
;(async()=>{
 const browser=await chromium.launch({channel:'msedge',headless:true})
 try{
 const page=await browser.newPage({viewport:{width:1080,height:800}})
 await page.addInitScript(()=>{
 window.calls=[]
 window.TeslaAppStoreBridge={execHost:async(_,cmd)=>{calls.push(cmd);return {ok:true,stdout:JSON.stringify(cmd==='status'?{engine:'Godot',model:'factory',park:true,compatible:true,flag:false,busy:false}:{queued:true})}}}
 })
 await page.goto(require('node:url').pathToFileURL(__dirname+'/clyde.models/http/index.html').href)
 await page.waitForSelector('#apply:enabled',{timeout:2500})
 await page.screenshot({path:'preview.png',fullPage:true})
 await page.click('#Unreal')
 assert(await page.isDisabled('#apply'))
 await page.click('#switch');await page.click('#cancel')
 assert.deepEqual(await page.evaluate(()=>calls.filter(x=>x!=='status')),[])
 await page.click('#switch');await page.click('#ok')
 assert.deepEqual(await page.evaluate(()=>calls.filter(x=>x!=='status')),['Unreal'])
 }finally{await browser.close()}
})()
