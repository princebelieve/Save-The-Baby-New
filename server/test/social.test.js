import test from 'node:test';
import assert from 'node:assert/strict';
import {createApp} from '../src/app.js';
import {hash} from '../src/domain.js';
import {MemoryDb} from '../test-support/memory.js';

const DAY_MS=86400000;
function weeklyIds(now=Date.now()) {
 const date=new Date(now);
 const monday=((date.getUTCDay()+6)%7);
 const start=Date.UTC(date.getUTCFullYear(),date.getUTCMonth(),date.getUTCDate())-monday*DAY_MS;
 return {current:`rally-${Math.floor(start/DAY_MS)}`,previous:`rally-${Math.floor((start-7*DAY_MS)/DAY_MS)}`};
}

async function fixture(t) {
 const db=new MemoryDb();
 const aliceToken='a'.repeat(48),bobToken='b'.repeat(48);
 const completed={'1':3,'2':2,'3':1,'4':2,'1050':3,'1051':1};
 const levelTimes=Object.fromEntries(Object.keys(completed).map(id=>[id,Math.floor(Date.now()/1000)]));
 for(const [id,name,friendCode,token] of [['alice','Alice','B7K3M2Q9',aliceToken],['bob','Bob','C8D4N6R3',bobToken]]) {
  await db.collection('users').insertOne({_id:id,name,friendCode,wallet:0,revision:0,save:{campaign:{coins:0,lives:3,boosters:{},completed_levels:completed,level_completion_times:levelTimes,level_completion_stars:completed}}});
  await db.collection('sessions').insertOne({_id:hash(token),userId:id,expires:new Date(Date.now()+60000)});
 }
 const app=createApp({db,client:db,oauth:{},play:{},baseUrl:'http://localhost:3000',clientId:'test'});
 const server=app.listen(0,'127.0.0.1');await new Promise(resolve=>server.once('listening',resolve));
 t.after(()=>{server.closeAllConnections();server.close();});
 const base=`http://127.0.0.1:${server.address().port}`;
 async function request(path,method='GET',body,token=aliceToken) {
  const response=await fetch(base+path,{method,headers:{'Content-Type':'application/json',...(token?{Authorization:`Bearer ${token}`}:{})},body:body===undefined?undefined:JSON.stringify(body)});
  return {status:response.status,body:await response.json()};
 }
 return {db,base,request,aliceToken,bobToken};
}

test('friend codes require consent and life requests/gifts are claim-safe',async t=>{
 const f=await fixture(t);
 assert.equal((await f.request('/v1/social', 'GET', undefined, '')).status,401);
 assert.equal((await f.request('/v1/social/friends/request','POST',{friendCode:'C8D4N6R3'})).body.status,'pending');
 let bob=await f.request('/v1/social','GET',undefined,f.bobToken);
 assert.deepEqual(bob.body.incomingFriends,[{friendCode:'B7K3M2Q9'}]);
 assert.equal((await f.request('/v1/social/friends/respond','POST',{friendCode:'B7K3M2Q9',accept:true},f.bobToken)).body.status,'accepted');
 assert.deepEqual((await f.request('/v1/social')).body.friends,[{friendCode:'C8D4N6R3'}]);
 const requested=await f.request('/v1/social/life-requests','POST',{friendCode:'C8D4N6R3'});
 assert.equal(requested.status,200);
 assert.equal((await f.request('/v1/social/life-requests/'+requested.body.id+'/gift','POST',{},f.bobToken)).body.status,'gifted');
 const inbox=await f.request('/v1/social');
 assert.equal(inbox.body.lifeGifts.length,1);
 const giftId=inbox.body.lifeGifts[0].id;
 const claimed=await f.request('/v1/social/life-gifts/'+giftId+'/claim','POST',{});
 assert.equal(claimed.status,200);assert.equal(claimed.body.save.campaign.lives,4);assert.equal(claimed.body.revision,1);
 const replay=await f.request('/v1/social/life-gifts/'+giftId+'/claim','POST',{});
 assert.equal(replay.status,200);assert.equal(replay.body.save.campaign.lives,4);assert.equal(replay.body.revision,1);
 const maxed=(await f.db.collection('users').findOne({_id:'alice'})).save;
 maxed.campaign.lives=5;
 await f.db.collection('users').updateOne({_id:'alice'},{$set:{save:maxed}});
 const pendingId='f'.repeat(64);
 await f.db.collection('lifeGifts').insertOne({_id:pendingId,recipientId:'alice',senderId:'bob',status:'pending'});
 assert.equal((await f.request(`/v1/social/life-gifts/${pendingId}/claim`,'POST',{})).status,409);
 assert.equal((await f.db.collection('lifeGifts').findOne({_id:pendingId})).status,'pending');
});

test('challenge links open the same unlocked case and store one result per player',async t=>{
 const f=await fixture(t);
 const created=await f.request('/v1/social/challenges','POST',{levelId:2});
 assert.equal(created.status,200);assert.equal(created.body.levelId,2);
 const page=await fetch(`${f.base}/challenge/${created.body.code}`);
 assert.equal(page.status,200);assert.match(await page.text(),/savethebaby:\/\/challenge\//);
 const joined=await f.request('/v1/social/challenges/join','POST',{code:created.body.code},f.bobToken);
 assert.equal(joined.status,200);assert.equal(joined.body.levelId,2);
 const third=await f.db.collection('users').insertOne({_id:'charlie',name:'Charlie',friendCode:'D9E5P7S4',wallet:0,revision:0,save:{campaign:{completed_levels:{'1':1},lives:3}}});
 await f.db.collection('sessions').insertOne({_id:hash('c'.repeat(48)),userId:third.insertedId,expires:new Date(Date.now()+60000)});
 assert.equal((await f.request('/v1/social/challenges/join','POST',{code:created.body.code},'c'.repeat(48))).status,409);
 const first=await f.request(`/v1/social/challenges/${created.body.code}/result`,'POST',{levelId:2,won:true,stars:3,movesRemaining:8});
 assert.equal(first.status,200);assert.equal(first.body.results.creator.score,308);
 const replay=await f.request(`/v1/social/challenges/${created.body.code}/result`,'POST',{levelId:2,won:false,stars:0,movesRemaining:0});
 assert.equal(replay.body.results.creator.score,308);
 assert.equal((await f.request(`/v1/social/challenges/${created.body.code}/result`,'POST',{levelId:2,won:false,stars:0,movesRemaining:0},f.bobToken)).body.results.opponent.won,false);
 assert.equal((await f.request(`/v1/social/challenges/${created.body.code}`)).body.results.opponent.won,false);
 const challengeId=hash(created.body.code);
 await f.db.collection('challenges').updateOne({_id:challengeId},{$set:{expires:new Date(Date.now()-1000)}});
 assert.equal((await f.request(`/v1/social/challenges/${created.body.code}/result`,'POST',{levelId:2,won:true,stars:3,movesRemaining:8})).status,404);
 const endless=await f.request('/v1/social/challenges','POST',{levelId:1051});
 assert.equal(endless.status,200);assert.equal(endless.body.levelId,1051);
 const endlessJoin=await f.request('/v1/social/challenges/join','POST',{code:endless.body.code},f.bobToken);
 assert.equal(endlessJoin.status,200);assert.equal(endlessJoin.body.levelId,1051);
 const endlessResult=await f.request(`/v1/social/challenges/${endless.body.code}/result`,'POST',{levelId:1051,won:true,stars:2,movesRemaining:3});
 assert.equal(endlessResult.status,200);assert.equal(endlessResult.body.results.creator.score,203);
});

test('weekly rally uses server-saved clears, caps entries, and pays one virtual prize',async t=>{
 const f=await fixture(t);
 const current=await f.request('/v1/social/competition');
 assert.equal(current.status,200);
 assert.equal(current.body.current.entries.length,0);
 let alice=await f.db.collection('users').findOne({_id:'alice'});
 alice.save.campaign.level_completion_stars['1']=1;
 await f.db.collection('users').updateOne({_id:'alice'},{$set:{save:alice.save}});
 const first=await f.request('/v1/social/competition/results','POST',{levelId:1051});
 assert.equal(first.status,200);assert.equal(first.body.levelId,1051);assert.equal(first.body.points,1);
 const concurrent=await Promise.all([2,3,4].map(levelId=>f.request('/v1/social/competition/results','POST',{levelId})));
 assert.deepEqual(concurrent.map(result=>result.status).sort(),[200,200,429]);
 const blockedLevel=[2,3,4][concurrent.findIndex(result=>result.status===429)];
 const otherPoints=concurrent.filter(result=>result.status===200).reduce((sum,result)=>sum+result.body.points,0);
 const replay=await f.request('/v1/social/competition/results','POST',{levelId:1051});
 assert.equal(replay.body.totalPoints,1+otherPoints);
 assert.equal((await f.request('/v1/social/competition/results','POST',{levelId:blockedLevel})).status,429);
 assert.equal((await f.request('/v1/social/competition/results','POST',{levelId:20})).status,409);
 const entryId=hash(`${current.body.current.id}:alice:1051`);
 await f.db.collection('competitionEntries').updateOne({_id:entryId},{$set:{firstScoreAt:Date.now()-60000}});
 alice=await f.db.collection('users').findOne({_id:'alice'});
 alice.save.campaign.level_completion_stars['1051']=3;
 alice.save.campaign.level_completion_times['1051']=Math.floor(Date.now()/1000);
 await f.db.collection('users').updateOne({_id:'alice'},{$set:{save:alice.save}});
 const improved=await f.request('/v1/social/competition/results','POST',{levelId:1051});
 assert.equal(improved.body.points,3);assert.equal(improved.body.totalPoints,3+otherPoints);
 assert.ok((await f.db.collection('competitionEntries').findOne({_id:entryId})).firstScoreAt>Date.now()-60000);
 alice=await f.db.collection('users').findOne({_id:'alice'});
 alice.save.campaign.level_completion_stars['1051']=2;
 alice.save.campaign.level_completion_times['1051']=Math.floor(Date.now()/1000);
 await f.db.collection('users').updateOne({_id:'alice'},{$set:{save:alice.save}});
 const lowerReplay=await f.request('/v1/social/competition/results','POST',{levelId:1051});
 assert.equal(lowerReplay.body.points,3);assert.equal(lowerReplay.body.totalPoints,3+otherPoints);
 const event=weeklyIds().previous;
 await f.db.collection('competitionEntries').insertOne({_id:'previous-alice',eventId:event,userId:'alice',friendCode:'B7K3M2Q9',points:9,firstScoreAt:1});
 await f.db.collection('competitionEntries').insertOne({_id:'previous-bob',eventId:event,userId:'bob',friendCode:'C8D4N6R3',points:5,firstScoreAt:2});
 const older=`rally-${Number(event.slice('rally-'.length))-7}`;
 await f.db.collection('competitionEntries').insertOne({_id:'older-alice',eventId:older,userId:'alice',friendCode:'B7K3M2Q9',points:6,firstScoreAt:3});
 const history=await f.request('/v1/social/competition');
 assert.equal(history.body.pastEvents.length,2);
 const paid=await f.request('/v1/social/competition/claim','POST',{eventId:event});
 assert.equal(paid.status,200);assert.equal(paid.body.prize,500);assert.equal(paid.body.wallet,500);
 const replayPrize=await f.request('/v1/social/competition/claim','POST',{eventId:event});
 assert.equal(replayPrize.body.alreadyClaimed,true);assert.equal(replayPrize.body.wallet,500);
 assert.equal((await f.request('/v1/social/competition/claim','POST',{eventId:older})).status,200);
 assert.equal((await f.request('/v1/me')).body.wallet,1000);
 assert.equal((await f.request('/v1/social/competition/claim','POST',{eventId:current.body.current.id})).status,409);
});

test('legacy accounts receive a private code and deletion removes social profile data',async t=>{
 const f=await fixture(t);
 await f.db.collection('users').insertOne({_id:'legacy',name:'Legacy',wallet:0,revision:0,save:{campaign:{lives:5}}});
 const token='l'.repeat(48);
 await f.db.collection('sessions').insertOne({_id:hash(token),userId:'legacy',expires:new Date(Date.now()+60000)});
 const social=await f.request('/v1/social','GET',undefined,token);
 assert.match(social.body.friendCode,/^[A-HJ-NP-Z2-9]{8}$/);
 await f.request('/v1/social/friends/request','POST',{friendCode:'B7K3M2Q9'},token);
 assert.equal((await f.db.collection('friends').findOne({_id:hash('legacy:alice')})).status,'outgoing');
 assert.equal((await f.request('/v1/account','DELETE',{},token)).status,200);
 assert.equal(await f.db.collection('friends').findOne({_id:hash('legacy:alice')}),null);
 assert.equal(await f.db.collection('users').findOne({_id:'legacy'}),null);
});
