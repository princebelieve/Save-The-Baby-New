import {hash, random, requireThat, addSupply, profile} from './domain.js';

const DAY_MS=86400000;
const FRIEND_CODE_PATTERN=/^[A-HJ-NP-Z2-9]{8}$/;
const CHALLENGE_PATTERN=/^[A-Za-z0-9_-]{43}$/;

function makeFriendCode() {
 for(let attempt=0;attempt<8;attempt++) {
  const code=random().toUpperCase().replace(/[^A-HJ-NP-Z2-9]/g,'').slice(0,8);
  if(code.length===8) return code;
 }
 throw new Error('Could not allocate a friend code');
}

async function ensureFriendCode(users,user) {
 for(let attempt=0;attempt<5;attempt++) {
  const latest=await users.findOne({_id:user._id});
  if(latest?.friendCode) return latest.friendCode;
  const friendCode=makeFriendCode();
  try {
   await users.findOneAndUpdate({_id:user._id,friendCode:null},{$set:{friendCode}},{returnDocument:'after'});
  } catch(error) { if(error.code!==11000) throw error; }
 }
 const latest=await users.findOne({_id:user._id});
 requireThat(latest?.friendCode,503,'Friend codes are temporarily unavailable. Please retry.');
 return latest.friendCode;
}

function eventWindow(now=Date.now()) {
 const date=new Date(now);
 const daysSinceMonday=(date.getUTCDay()+6)%7;
 const start=Date.UTC(date.getUTCFullYear(),date.getUTCMonth(),date.getUTCDate())-daysSinceMonday*DAY_MS;
 const end=start+7*DAY_MS;
 return {id:`rally-${Math.floor(start/DAY_MS)}`,start,end};
}

function previousEvent(now=Date.now()) {
 const current=eventWindow(now);
 return {id:`rally-${Math.floor((current.start-7*DAY_MS)/DAY_MS)}`,start:current.start-7*DAY_MS,end:current.start};
}

function closedEvents(now=Date.now(),count=13) {
 const current=eventWindow(now);
 return Array.from({length:count},(_,index)=>{
  const start=current.start-(index+1)*7*DAY_MS;
  return {id:`rally-${Math.floor(start/DAY_MS)}`,start,end:start+7*DAY_MS};
 });
}

function relationId(a,b) { return hash(`${a}:${b}`); }
function sortedEntries(entries) {
 const totals=new Map();
 for(const entry of entries) {
  const current=totals.get(entry.userId)||{userId:entry.userId,friendCode:entry.friendCode,points:0,firstScoreAt:0};
  current.points+=entry.points;
  current.firstScoreAt=Math.max(current.firstScoreAt,entry.firstScoreAt);
  totals.set(entry.userId,current);
 }
 return [...totals.values()].sort((a,b)=>b.points-a.points||a.firstScoreAt-b.firstScoreAt||a.friendCode.localeCompare(b.friendCode));
}

function visibleChallengeResults(challenge) {
 const all=challenge.results||{};
 return {creator:all[challenge.creatorId]||null,opponent:challenge.opponentId?all[challenge.opponentId]||null:null};
}

async function rows(collection,query,options={}) { return collection.find(query,options).toArray(); }

function unlockedFromSave(save,levelId) {
 const campaign=save?.campaign;
 if(!campaign||typeof campaign!=='object') return false;
 const completed=campaign.completed_levels&&typeof campaign.completed_levels==='object'?campaign.completed_levels:{};
 let highest=0;
 for(const key of Object.keys(completed)) if(Number.isInteger(Number(key))&&Number(completed[key])>0) highest=Math.max(highest,Number(key));
 return levelId<=Math.max(1,highest+1);
}

function sanitizeCode(code) { return typeof code==='string'&&FRIEND_CODE_PATTERN.test(code); }

export function mountSocialRoutes(app,{db,client,users,transaction,baseUrl}) {
 const friends=db.collection('friends');
 const requests=db.collection('lifeRequests');
 const gifts=db.collection('lifeGifts');
 const challenges=db.collection('challenges');
 const entries=db.collection('competitionEntries');
 const entryCounters=db.collection('competitionEntryCounters');
 const prizes=db.collection('competitionPrizes');

 async function requireFriend(ownerId,friendId) {
  const row=await friends.findOne({_id:relationId(ownerId,friendId),ownerId,friendId,status:'accepted'});
  requireThat(row,403,'Add this player as a friend first.');
  return row;
 }

 async function competitionView(user) {
  const current=eventWindow();
  const currentRows=sortedEntries(await rows(entries,{eventId:current.id}));
  const currentRank=currentRows.findIndex(row=>row.userId===user._id)+1;
  const pastEvents=[];
  for(const event of closedEvents()) {
   const eventRows=sortedEntries(await rows(entries,{eventId:event.id}));
   const rank=eventRows.findIndex(row=>row.userId===user._id)+1;
   if(rank===0) continue;
   const prize=await prizes.findOne({_id:hash(`${event.id}:${user._id}`)});
   pastEvents.push({id:event.id,startsAt:event.start,endsAt:event.end,rank,points:eventRows[rank-1].points,prize:[500,250,100][rank-1]||0,prizeClaimed:Boolean(prize),entries:eventRows.slice(0,20).map((row,index)=>({rank:index+1,player:row.friendCode,points:row.points}))});
  }
  const previous=previousEvent();
  return {
   current:{id:current.id,startsAt:current.start,endsAt:current.end,points:currentRows.find(row=>row.userId===user._id)?.points||0,rank:currentRank,entries:currentRows.slice(0,20).map((row,index)=>({rank:index+1,player:row.friendCode,points:row.points}))},
   previous:{id:previous.id,startsAt:previous.start,endsAt:previous.end},pastEvents
  };
 }

 app.get('/challenge/:code',async(req,res)=>{
  const code=String(req.params.code||'');
  if(!CHALLENGE_PATTERN.test(code)) return res.status(404).type('html').send('Challenge link is invalid or expired.');
  const challenge=await challenges.findOne({_id:hash(code),expires:{$gt:new Date()}});
  if(!challenge) return res.status(404).type('html').send('Challenge link is invalid or expired.');
  const deepLink=`savethebaby://challenge/${encodeURIComponent(code)}`;
  const appLink=`${baseUrl}/challenge/${encodeURIComponent(code)}`;
  return res.set('Cache-Control','no-store').set('Content-Security-Policy',"default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'").type('html').send(`<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Save The Baby friend challenge</title><style>body{margin:0;min-height:100vh;display:grid;place-items:center;padding:24px;box-sizing:border-box;background:#e9f4f2;color:#203644;font:18px system-ui,sans-serif}main{max-width:560px;padding:32px;border:1px solid #bed9d5;border-radius:24px;background:#fff;box-shadow:0 18px 42px #20364420}h1{color:#176b61}a{display:flex;min-height:52px;align-items:center;justify-content:center;padding:8px 18px;border-radius:12px;background:#176b61;color:white;font-weight:750;text-decoration:none}code{display:block;margin:18px 0;padding:14px;border-radius:10px;background:#edf3f2;overflow-wrap:anywhere}</style></head><body><main><h1>You're invited to case ${challenge.levelId}</h1><p>Open the same case in Save The Baby. Sign in and unlock this case to play the friend challenge.</p><a href="${deepLink}">Open challenge in Save The Baby</a><p>If the game does not open, enter this one-time challenge code in Friends &amp; Events:</p><code>${code}</code><p>The invite expires in 14 days. It contains no payment or account sign-in details.</p><a href="${appLink}">Open this invite page again</a></main></body></html>`);
 });

 app.get('/v1/social',async(req,res)=>{
  const friendCode=await ensureFriendCode(users,req.user);
  const [relationships,incomingRequests,outgoingRequests,receivedGifts,sentRequests,createdChallenges,joinedChallenges,competition]=await Promise.all([
   rows(friends,{ownerId:req.user._id}),
   rows(requests,{recipientId:req.user._id,status:'open'}),
   rows(requests,{requesterId:req.user._id,status:'open'}),
   rows(gifts,{recipientId:req.user._id,status:'pending'}),
   rows(requests,{requesterId:req.user._id}),
   rows(challenges,{creatorId:req.user._id,expires:{$gt:new Date()}}),
   rows(challenges,{opponentId:req.user._id,expires:{$gt:new Date()}}),
   competitionView(req.user)
  ]);
  res.json({friendCode,friends:relationships.filter(row=>row.status==='accepted').map(row=>({friendCode:row.friendCode})),incomingFriends:relationships.filter(row=>row.status==='incoming').map(row=>({friendCode:row.friendCode})),outgoingFriends:relationships.filter(row=>row.status==='outgoing').map(row=>({friendCode:row.friendCode})),incomingLifeRequests:incomingRequests.map(row=>({id:row._id,friendCode:row.requesterCode,createdAt:row.created})),outgoingLifeRequests:outgoingRequests.map(row=>({id:row._id,friendCode:row.recipientCode,status:row.status,createdAt:row.created})),lifeGifts:receivedGifts.map(row=>({id:row._id,friendCode:row.senderCode,createdAt:row.created})),sentLifeGifts:(await rows(gifts,{senderId:req.user._id,status:'pending'})).map(row=>({friendCode:row.recipientCode,createdAt:row.created})),challenges:[...createdChallenges,...joinedChallenges].map(row=>({code:row.publicCode,levelId:row.levelId,creatorCode:row.creatorCode,opponentCode:row.opponentCode||'',joined:Boolean(row.opponentId),results:visibleChallengeResults(row),expiresAt:row.expires})),competition});
 });
 app.get('/v1/social/competition',async(req,res)=>res.json(await competitionView(req.user)));

 app.post('/v1/social/friends/request',async(req,res)=>{
  const friendCode=req.body.friendCode;
  requireThat(sanitizeCode(friendCode),400,'Enter a valid friend code.');
  const ownCode=await ensureFriendCode(users,req.user);
  const target=await users.findOne({friendCode});
  requireThat(target,404,'No player uses that friend code. Check the code and try again.');
  requireThat(target._id!==req.user._id,400,'That is your own friend code.');
  const myId=relationId(req.user._id,target._id),theirId=relationId(target._id,req.user._id);
  const outgoing=await rows(friends,{ownerId:req.user._id,status:'outgoing'});
  const existing=await friends.findOne({_id:myId});
  requireThat(existing||outgoing.length<20,429,'You have 20 friend requests waiting. Wait for replies before sending more.');
  let result='pending';
  await transaction(async session=>{
   const mine=await friends.findOne({_id:myId},{session});
   const theirs=await friends.findOne({_id:theirId},{session});
   if(mine?.status==='accepted') { result='accepted'; return; }
   if(mine?.status==='incoming') {
    await friends.updateOne({_id:myId},{$set:{status:'accepted',updated:new Date()}},{session});
    await friends.updateOne({_id:theirId},{$set:{status:'accepted',updated:new Date()}},{session});
    result='accepted';
    return;
   }
   if(mine?.status==='outgoing') return;
   await friends.insertOne({_id:myId,ownerId:req.user._id,friendId:target._id,friendCode:target.friendCode,status:'outgoing',created:new Date()},{session});
   await friends.insertOne({_id:theirId,ownerId:target._id,friendId:req.user._id,friendCode:ownCode,status:'incoming',created:new Date()},{session});
  });
  res.json({status:result});
 });

 app.post('/v1/social/friends/respond',async(req,res)=>{
  const {friendCode,accept}=req.body;
  requireThat(sanitizeCode(friendCode)&&typeof accept==='boolean',400,'Invalid friend response.');
  const target=await users.findOne({friendCode});
  requireThat(target&&target._id!==req.user._id,404,'Friend request not found.');
  const myId=relationId(req.user._id,target._id),theirId=relationId(target._id,req.user._id);
  const mine=await friends.findOne({_id:myId,ownerId:req.user._id,friendId:target._id,status:'incoming'});
  requireThat(mine,404,'Friend request is no longer waiting.');
  await transaction(async session=>{
   if(accept) {
    await friends.updateOne({_id:myId},{$set:{status:'accepted',updated:new Date()}},{session});
    await friends.updateOne({_id:theirId},{$set:{status:'accepted',updated:new Date()}},{session});
   } else {
    await friends.deleteOne({_id:myId},{session});
    await friends.deleteOne({_id:theirId},{session});
   }
  });
  res.json({status:accept?'accepted':'declined'});
 });

 app.post('/v1/social/friends/remove',async(req,res)=>{
  const friendCode=req.body.friendCode;
  requireThat(sanitizeCode(friendCode),400,'Enter a valid friend code.');
  const target=await users.findOne({friendCode});
  requireThat(target&&target._id!==req.user._id,404,'Friend was not found.');
  const myId=relationId(req.user._id,target._id),theirId=relationId(target._id,req.user._id);
  await transaction(async session=>{await friends.deleteOne({_id:myId},{session});await friends.deleteOne({_id:theirId},{session});});
  res.json({ok:true});
 });

 app.post('/v1/social/life-requests',async(req,res)=>{
  const friendCode=req.body.friendCode;
  requireThat(sanitizeCode(friendCode),400,'Enter a valid friend code.');
  const target=await users.findOne({friendCode});
  requireThat(target&&target._id!==req.user._id,404,'Friend was not found.');
  await requireFriend(req.user._id,target._id);
  const day=Math.floor(Date.now()/DAY_MS);
  const id=hash(`${req.user._id}:${target._id}:${day}`);
  let request=await requests.findOne({_id:id});
  if(!request) {
   const recent=await requests.findOne({requesterId:req.user._id,recipientId:target._id,created:{$gt:new Date(Date.now()-DAY_MS)}});
   if(recent) request=recent;
   else {
    request={_id:id,requesterId:req.user._id,recipientId:target._id,requesterCode:await ensureFriendCode(users,req.user),recipientCode:target.friendCode,status:'open',created:new Date()};
    try { await requests.insertOne(request); } catch(error) { if(error.code!==11000) throw error; request=await requests.findOne({_id:id}); }
   }
  }
  res.json({id:request._id,status:request.status});
 });

 app.post('/v1/social/life-requests/:id/gift',async(req,res)=>{
  const requestId=String(req.params.id||'');
  requireThat(/^[a-f0-9]{64}$/.test(requestId),400,'Life request not found.');
  const giftId=hash(`life-gift:${requestId}`);
  const request=await requests.findOne({_id:requestId,recipientId:req.user._id});
  requireThat(request,404,'Life request not found.');
  if(request.status==='gifted') return res.json({status:'gifted',giftId});
  requireThat(request.status==='open',409,'This life request is no longer open.');
  await requireFriend(request.recipientId,request.requesterId);
  await transaction(async session=>{
   const latest=await requests.findOne({_id:requestId,recipientId:req.user._id,status:'open'},{session});
   requireThat(latest,409,'This life request is no longer open.');
   await gifts.insertOne({_id:giftId,senderId:req.user._id,recipientId:request.requesterId,senderCode:await ensureFriendCode(users,req.user),recipientCode:request.requesterCode,status:'pending',created:new Date()},{session});
   await requests.updateOne({_id:requestId,status:'open'},{$set:{status:'gifted',giftId,updated:new Date()}},{session});
  });
  res.json({status:'gifted',giftId});
 });

 app.post('/v1/social/life-gifts/:id/claim',async(req,res)=>{
  const id=String(req.params.id||'');
  requireThat(/^[a-f0-9]{64}$/.test(id),400,'Life gift not found.');
  const gift=await gifts.findOne({_id:id,recipientId:req.user._id});
  requireThat(gift,404,'Life gift not found.');
  if(gift.status==='claimed') return res.json(profile(await users.findOne({_id:req.user._id})));
  requireThat(gift.status==='pending',409,'Life gift is no longer available.');
  const updated=await transaction(async session=>{
   const current=await users.findOne({_id:req.user._id},{session});
   requireThat(current?.save,409,'Save your campaign to your account before claiming a life.');
   requireThat(Number(current.save.campaign?.lives||0)<5,409,'Lives are full. The gift will stay here until you have room.');
   const currentGift=await gifts.findOne({_id:id,recipientId:req.user._id,status:'pending'},{session});
   if(!currentGift) {
    const already=await gifts.findOne({_id:id,recipientId:req.user._id,status:'claimed'},{session});
    requireThat(already,409,'Life gift is no longer available.');
    return current;
   }
   const save=addSupply(current.save,'life');
   const changed=await users.updateOne({_id:current._id,revision:current.revision},{$set:{save,updated:new Date()},$inc:{revision:1}},{session});
   requireThat(changed.matchedCount===1,409,'Cloud progress changed. Reload it before claiming this life.');
   await gifts.updateOne({_id:id,recipientId:req.user._id,status:'pending'},{$set:{status:'claimed',claimedAt:new Date()}},{session});
   return await users.findOne({_id:current._id},{session});
  });
  res.json(profile(updated));
 });

 app.post('/v1/social/challenges',async(req,res)=>{
  const levelId=req.body.levelId;
  requireThat(Number.isSafeInteger(levelId)&&levelId>=1&&levelId<=1050,400,'Choose a valid campaign case.');
  requireThat(req.user.save&&unlockedFromSave(req.user.save,levelId),403,'Save your progress and choose a case you have unlocked.');
  const recent=await rows(challenges,{creatorId:req.user._id,created:{$gt:new Date(Date.now()-DAY_MS)}});
  requireThat(recent.length<5,429,'You can create five case invites per day. Share one of your open challenges first.');
  const code=random();
  const creatorCode=await ensureFriendCode(users,req.user);
  const expires=new Date(Date.now()+14*DAY_MS);
  const row={_id:hash(code),publicCode:code,creatorId:req.user._id,creatorCode,levelId,opponentId:null,opponentCode:'',results:{},created:new Date(),expires};
  await challenges.insertOne(row);
  res.json({code,levelId,url:`${baseUrl}/challenge/${code}`,expiresAt:expires});
 });

 app.post('/v1/social/challenges/join',async(req,res)=>{
  const code=req.body.code;
  requireThat(typeof code==='string'&&CHALLENGE_PATTERN.test(code),400,'Challenge code is invalid.');
  const challenge=await challenges.findOne({_id:hash(code),expires:{$gt:new Date()}});
  requireThat(challenge,404,'Challenge has expired or was already removed.');
  requireThat(challenge.creatorId!==req.user._id,400,'You created this challenge. Share it with a friend.');
  requireThat(req.user.save&&unlockedFromSave(req.user.save,challenge.levelId),403,'Save your progress and unlock this case before joining.');
  const opponentCode=await ensureFriendCode(users,req.user);
  const joined=await transaction(async session=>{
   const current=await challenges.findOne({_id:challenge._id,expires:{$gt:new Date()}},{session});
   requireThat(current,404,'Challenge has expired.');
   if(current.opponentId) {
    requireThat(current.opponentId===req.user._id,409,'This challenge was already joined by another player.');
    return current;
   }
   current.opponentId=req.user._id;
   current.opponentCode=opponentCode;
   current.joinedAt=new Date();
   await challenges.updateOne({_id:current._id,opponentId:null},{$set:{opponentId:req.user._id,opponentCode,joinedAt:current.joinedAt}},{session});
   return current;
  });
  res.json({code,levelId:joined.levelId,creatorCode:joined.creatorCode,opponentCode,joined:true});
 });

 app.get('/v1/social/challenges/:code',async(req,res)=>{
  const code=String(req.params.code||'');
  requireThat(CHALLENGE_PATTERN.test(code),400,'Challenge code is invalid.');
  const challenge=await challenges.findOne({_id:hash(code)});
  requireThat(challenge&&(challenge.creatorId===req.user._id||challenge.opponentId===req.user._id),404,'Challenge not found.');
  res.json({code,levelId:challenge.levelId,creatorCode:challenge.creatorCode,opponentCode:challenge.opponentCode||'',results:visibleChallengeResults(challenge),expiresAt:challenge.expires,expired:challenge.expires<=new Date()});
 });

 app.post('/v1/social/challenges/:code/result',async(req,res)=>{
  const code=String(req.params.code||'');
  const {levelId,won,stars,movesRemaining}=req.body;
  requireThat(CHALLENGE_PATTERN.test(code)&&Number.isSafeInteger(levelId)&&typeof won==='boolean'&&Number.isSafeInteger(stars)&&stars>=0&&stars<=3&&Number.isSafeInteger(movesRemaining)&&movesRemaining>=0&&movesRemaining<=100,400,'Invalid challenge result.');
  const challengeId=hash(code);
  const result=await transaction(async session=>{
   const challenge=await challenges.findOne({_id:challengeId,levelId,expires:{$gt:new Date()}},{session});
   requireThat(challenge&&(challenge.creatorId===req.user._id||challenge.opponentId===req.user._id),404,'Challenge not found.');
   const results=challenge.results||{};
   if(!results[req.user._id]) {
    const record={won,stars:won?stars:0,movesRemaining:won?movesRemaining:0,score:won?stars*100+movesRemaining:0,createdAt:new Date()};
    results[req.user._id]=record;
    await challenges.updateOne({_id:challengeId},{$set:{results,updated:new Date()}},{session});
   }
   return {code,levelId:challenge.levelId,creatorCode:challenge.creatorCode,opponentCode:challenge.opponentCode||'',results:visibleChallengeResults({...challenge,results})};
  });
  res.json(result);
 });

 app.post('/v1/social/competition/results',async(req,res)=>{
  const levelId=req.body.levelId;
  requireThat(Number.isSafeInteger(levelId)&&levelId>=1&&levelId<=1050,400,'Choose a valid campaign case.');
  const current=eventWindow();
  const user=await users.findOne({_id:req.user._id});
  const campaign=user?.save?.campaign||{};
  const stars=Number(campaign.level_completion_stars?.[String(levelId)]||0);
  const points=Number(campaign.level_points?.[String(levelId)]||0);
  const completedAt=Number(campaign.level_completion_times?.[String(levelId)]||0);
  requireThat(stars>=1&&stars<=3&&Number.isSafeInteger(stars),409,'Clear this case in the current game and save your progress before entering the rally.');
  requireThat(Number.isSafeInteger(points)&&points>0&&points<=1000000000,409,'Save a valid score for this case before entering the rally.');
  requireThat(completedAt*1000>=current.start&&completedAt*1000<current.end,409,'This rally counts cases cleared since Monday UTC. Replay and clear this case this week to enter it.');
  const friendCode=await ensureFriendCode(users,user);
  const id=hash(`${current.id}:${user._id}:${levelId}`);
  const today=Math.floor(Date.now()/DAY_MS);
  const counterId=hash(`${current.id}:${user._id}:${today}`);
  let entry;
  try {
   await transaction(async session=>{
    const existingEntry=await entries.findOne({_id:id},{session});
    if(existingEntry) {
     entry=existingEntry;
     const bestStars=Math.max(stars,Number(existingEntry.stars)||0);
     const bestPoints=Math.max(points,Number(existingEntry.points)||0);
     if(bestStars!==existingEntry.stars||bestPoints!==existingEntry.points) {
      const firstScoreAt=Date.now();
      const improved=await entries.updateOne({_id:id,points:existingEntry.points},{$set:{stars:bestStars,points:bestPoints,firstScoreAt}},{session});
      requireThat(improved.matchedCount===1,409,'Rally score changed. Please retry.');
      entry={...existingEntry,stars:bestStars,points:bestPoints,firstScoreAt};
     }
     return;
    }
    const counter=await entryCounters.findOne({_id:counterId},{session});
    if(counter) {
     requireThat(counter.count<3,429,'You have entered three cases today. Come back tomorrow for the next rally entries.');
     const reserved=await entryCounters.updateOne({_id:counterId,count:counter.count},{$inc:{count:1}},{session});
     requireThat(reserved.matchedCount===1,409,'Rally entry changed. Please retry.');
    } else {
     await entryCounters.insertOne({_id:counterId,eventId:current.id,userId:user._id,day:today,count:1,expires:new Date(current.end+30*DAY_MS)},{session});
    }
    const existing=await rows(entries,{eventId:current.id,userId:user._id},{session});
    requireThat(existing.length<21,429,'Your entries for this weekly rally are complete.');
    entry={_id:id,eventId:current.id,userId:user._id,friendCode,levelId,stars,points,day:today,firstScoreAt:Date.now(),expires:new Date(current.end+90*DAY_MS)};
    await entries.insertOne(entry,{session});
   });
  } catch(error) {
   if(error.code!==11000) throw error;
   entry=await entries.findOne({_id:id});
   if(!entry) throw error;
  }
  const standings=sortedEntries(await rows(entries,{eventId:current.id}));
  res.json({eventId:current.id,levelId,points:entry.points,totalPoints:standings.find(row=>row.userId===user._id)?.points||0,rank:standings.findIndex(row=>row.userId===user._id)+1,entries:standings.slice(0,20).map((row,index)=>({rank:index+1,player:row.friendCode,points:row.points}))});
 });

 app.post('/v1/social/competition/claim',async(req,res)=>{
  const eventId=req.body.eventId;
  const event=closedEvents().find(item=>item.id===eventId);
  requireThat(event,409,'That rally is no longer available to claim. Prizes stay claimable for 90 days after an event.');
  const key=hash(`${eventId}:${req.user._id}`);
  const already=await prizes.findOne({_id:key});
  if(already) return res.json({...profile(await users.findOne({_id:req.user._id})),prize:already.coins,rank:already.rank,eventId,alreadyClaimed:true});
  const all=sortedEntries(await rows(entries,{eventId}));
  const rank=all.findIndex(row=>row.userId===req.user._id)+1;
  const reward=[500,250,100][rank-1]||0;
  requireThat(rank>0&&reward>0,409,'Only the top three case files earn a coin prize in this rally.');
  try {
   await transaction(async session=>{
    const claimed=await prizes.findOne({_id:key},{session});
    if(claimed) return;
    const changed=await users.updateOne({_id:req.user._id},{$inc:{wallet:reward}},{session});
    requireThat(changed.matchedCount===1,401,'Account no longer exists.');
    await prizes.insertOne({_id:key,eventId,userId:req.user._id,friendCode:all[rank-1].friendCode,rank,coins:reward,claimedAt:new Date()},{session});
   });
  } catch(error) { if(error.code!==11000) throw error; }
  const prize=await prizes.findOne({_id:key});
  res.json({...profile(await users.findOne({_id:req.user._id})),prize:prize.coins,rank:prize.rank,eventId,alreadyClaimed:false});
 });
}
