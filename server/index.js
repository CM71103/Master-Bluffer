const express  = require('express');
const http = require('http');
const crypto = require('crypto');
const {Server} = require('socket.io');
const cors = require('cors');
const helmet = require('helmet');
require('dotenv').config();
const mongo = require('./db');
const wordSource = require('./word_source');
const { CATEGORIES, DEFAULT_CATEGORY } = require('./word_bank');

const app = express();
// Helmet defaults add upgrade-insecure-requests, which rewrites every relative
// link to https. This server is often served over plain http (local preview),
// so drop that one directive and keep the rest of the default policy.
const cspDirectives = helmet.contentSecurityPolicy.getDefaultDirectives();
delete cspDirectives['upgrade-insecure-requests'];
app.use(helmet({contentSecurityPolicy:{useDefaults:false,directives:cspDirectives}}));
// Browser CORS: allow-list origins via CORS_ORIGIN (comma-separated). The
// Flutter mobile/desktop clients do not enforce browser CORS.
const allowedOrigins = (process.env.CORS_ORIGIN || '').split(',').map(s=>s.trim()).filter(Boolean);
app.use(cors(allowedOrigins.length ? {origin:allowedOrigins} : {}));
const safe = (fn)=>async(req,res)=>{
  try{
    const out = await fn(req,res);
    if(!res.headersSent) res.json(out);
  }
  catch(e){ console.log('api error',e.message); res.status(500).json({error:'server error'}); }
};
const badId = (res)=>{
  res.status(400).json({error:'invalid id'});
  return true;
};
app.get('/health',(req,res)=>res.json({ok:true,mongo:mongo.isConnected()}));
// Landing page so the preview host shows the service instead of a 404.
app.get('/',(req,res)=>{
  const hasApk = fs.existsSync(APK_PATH);
  res.type('html').send(`<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Bluff Master</title>
<style>
  *,*::before,*::after{box-sizing:border-box}
  body{font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:#101116;color:#F2EFE8;
       margin:0;display:grid;place-items:center;min-height:100vh;padding:24px}
  .card{background:#181A21;border:1px solid #2E323D;border-radius:20px;padding:32px 24px;max-width:440px;width:100%;
        box-shadow:0 14px 32px rgba(0,0,0,.6)}
  .brand{display:flex;align-items:center;gap:12px;margin-bottom:28px}
  .mark{width:26px;height:26px;border-radius:6px;background:#E8B33A;color:#191307;
        font-weight:900;display:grid;place-items:center;font-size:15px}
  .brand span{font-size:12px;font-weight:700;letter-spacing:2.6px}
  .eyebrow{font-size:11px;font-weight:700;letter-spacing:1.7px;color:#E8B33A;margin:0 0 12px}
  h1{margin:0 0 12px;font-size:32px;line-height:1.05;letter-spacing:-1.2px;color:#F7F4EC}
  p{color:#9CA2AE;font-size:15px;line-height:1.5;margin:0 0 20px}
  .btn{display:block;width:100%;text-align:center;background:#E8B33A;color:#191307;border:0;cursor:pointer;
        font:inherit;font-weight:700;font-size:16px;padding:16px;border-radius:10px;margin:0 0 10px}
  .btn:hover{background:#f0c158}
  .btn:focus-visible{outline:2px solid #F2EFE8;outline-offset:3px}
  .meta{display:flex;gap:10px;flex-wrap:wrap;margin-top:20px}
  .pill{border:1px solid #2E323D;border-radius:10px;padding:4px 10px;font-size:10px;
        letter-spacing:1.1px;font-weight:700;color:#9CA2AE}
  .pill.ok{color:#6FD39B;border-color:rgba(111,211,155,.42)}
  code{color:#E8B33A}
  .path{display:block;background:#22252E;border:1px solid #2E323D;border-radius:10px;
        padding:11px 12px;font-family:ui-monospace,SFMono-Regular,Menlo,monospace;font-size:12px;
        color:#F2EFE8;word-break:break-all;user-select:all}
  .hint{color:#9CA2AE;font-size:13px;line-height:1.5;margin:12px 0 0}
</style></head>
<body><div class="card">
  <div class="brand"><div class="mark">B</div><span>BLUFF MASTER</span></div>
  <p class="eyebrow">SOCIAL DEDUCTION · 4–10 PLAYERS</p>
  <h1>Everyone gets a word. One of them is a bluff.</h1>
  <p>Bluff Master server is running. Install the Android build, start a private room and share one six-letter code.</p>
  ${hasApk?'<p class="hint">Android build is ready at <code>/download</code> on this server — open that address for the install steps.</p>':'<p>The APK has not been built yet.</p>'}
  <div class="meta"><span class="pill ${mongo.isConnected()?'ok':''}">${mongo.isConnected()?'MongoDB connected':'in-memory (no MongoDB)'}</span><span class="pill">Socket.IO backend</span></div>
</div></body></html>`);
});
// Release APK download. Defaults to the Flutter build output; override with APK_PATH.
const path = require('path');
const fs = require('fs');
const APK_PATH = process.env.APK_PATH ||
  path.join(__dirname,'..','bluff_master','build','app','outputs','flutter-apk','app-release.apk');
// The install page. It is a real page, so the landing page never links
// straight at a binary.
app.get('/download',(req,res)=>{
  const hasApk = fs.existsSync(APK_PATH);
  const bytes = hasApk ? fs.statSync(APK_PATH).size : 0;
  const size = bytes ? (bytes/1048576).toFixed(1)+' MB' : 'not built yet';
  res.type('html').send(`<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Install Bluff Master</title>
<style>
  *,*::before,*::after{box-sizing:border-box}
  body{font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:#101116;color:#F2EFE8;
       margin:0;display:grid;place-items:center;min-height:100vh;padding:24px}
  .card{background:#181A21;border:1px solid #2E323D;border-radius:20px;padding:32px 24px;max-width:440px;width:100%;
        box-shadow:0 14px 32px rgba(0,0,0,.6)}
  .brand{display:flex;align-items:center;gap:12px;margin-bottom:28px}
  .mark{width:26px;height:26px;border-radius:6px;background:#E8B33A;color:#191307;
        font-weight:900;display:grid;place-items:center;font-size:15px}
  .brand span{font-size:12px;font-weight:700;letter-spacing:2.6px}
  .eyebrow{font-size:11px;font-weight:700;letter-spacing:1.7px;color:#E8B33A;margin:0 0 12px}
  h1{margin:0 0 12px;font-size:30px;line-height:1.06;letter-spacing:-1.1px;color:#F7F4EC}
  p{color:#9CA2AE;font-size:15px;line-height:1.5;margin:0 0 20px}
  ol{color:#F2EFE8;font-size:14px;line-height:1.55;padding-left:20px;margin:0 0 20px}
  li{margin-bottom:8px}
  .btn{display:block;width:100%;text-align:center;background:#E8B33A;color:#191307;border:0;cursor:pointer;
        font:inherit;font-weight:700;font-size:16px;padding:16px;border-radius:10px;margin:0 0 10px}
  .btn:hover{background:#f0c158}
  .btn:focus-visible,.back:focus-visible{outline:2px solid #F2EFE8;outline-offset:3px}
  .meta{display:flex;gap:10px;flex-wrap:wrap;margin:18px 0 0}
  .pill{border:1px solid #2E323D;border-radius:10px;padding:4px 10px;font-size:10px;
        letter-spacing:1.1px;font-weight:700;color:#9CA2AE}
  .back{background:none;border:0;padding:0;cursor:pointer;font:inherit;color:#E8B33A;font-size:13px;font-weight:600}
  .path{display:block;background:#22252E;border:1px solid #2E323D;border-radius:10px;
        padding:11px 12px;font-family:ui-monospace,SFMono-Regular,Menlo,monospace;font-size:12px;
        color:#F2EFE8;word-break:break-all;user-select:all}
  .hint{color:#9CA2AE;font-size:13px;line-height:1.5;margin:10px 0 0}
</style></head>
<body><div class="card">
  <div class="brand"><div class="mark">B</div><span>BLUFF MASTER</span></div>
  <p class="eyebrow">ANDROID BUILD · ${size}</p>
  <h1>Install it on the phone you play with.</h1>
  <p>Bluff Master needs Android 6 or newer. The download starts as soon as you tap the button.</p>
  <ol>
    <li>Tap the download button below.</li>
    <li>Open the file when it finishes, and allow installs from your browser if Android asks.</li>
    <li>Sign in with Google or play as a guest, then share your six-letter room code.</li>
  </ol>
  ${hasApk
    ? '<code class="path">/download/app-release.apk</code><p class="hint">Open that address on the phone to start the download.</p>'
    : '<p>The APK has not been built yet, so there is nothing to download.</p>'}
  <div class="meta">
    <span class="pill">${size}</span>
    <span class="pill">Version 1.0.0</span>
    <span class="pill">${mongo.isConnected()?'MongoDB connected':'in-memory (no MongoDB)'}</span>
  </div>
  <p style="margin-top:22px"><a class="back" href="/">&larr; Back to the game</a></p>
</div></body></html>`);
});

app.get('/download/app-release.apk',(req,res)=>{
  if(!fs.existsSync(APK_PATH)){ res.redirect(302,'/'); return; }
  res.download(APK_PATH,'BluffMaster-release.apk');
});
// Link checkers and download managers probe with HEAD before fetching.
app.head('/download/app-release.apk',(req,res)=>{
  if(!fs.existsSync(APK_PATH)){ res.status(404).end(); return; }
  res.type('application/vnd.android.package-archive')
    .set('Content-Length', String(fs.statSync(APK_PATH).size))
    .status(200).end();
});
app.get('/api/leaderboard',safe(()=>mongo.leaderboard()));
app.get('/api/recent',safe(()=>mongo.recentGames()));
app.get('/api/history/:uid',safe((req)=>mongo.history(req.params.uid)));
app.delete('/api/history/:id/:uid',safe(async(req,res)=>{
  if(!/^[a-fA-F0-9]{24}$/.test(req.params.id)){ res.status(400).json({error:'invalid id'}); return; }
  return {ok:await mongo.deleteGame(req.params.id,req.params.uid)};
}));

const server = http.createServer(app);
const io = new Server(server,{cors:{origin:allowedOrigins.length ? allowedOrigins : true}});
// Max bytes accepted for any client-supplied string field.
const MAX_NAME = 24;
const MAX_CLUE = 80;
const cleanText = (v,max)=>{
  if(typeof v!=='string') return '';
  return v.replace(/[\u0000-\u001f\u007f]/g,' ').trim().slice(0,max);
};


const rooms = new Map();

// Never send secret words or the imposter ID in lobby snapshots.
function lobbySnapshot(room){
  return {code:room.code,hostId:room.hostId,players:room.players,
    phase:room.phase,totalRounds:room.totalRounds,currentRound:room.currentRound,
    category:room.category};
}

// Round-flow timings (ms).
const WORD_REVEAL_MS = 5000;       // players study their secret word
const GAME_OVER_DELAY_MS = 15000;  // final scoreboard before returning to the lobby

function genCode(){
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  let c = '';
  for (let i=0;i<6;i++)
    c+=chars[crypto.randomInt(chars.length)];
  return rooms.has(c) ? genCode():c;
}

function getRoomBySocket(socketId){
  for(const room of rooms.values()){
    if(room.players.some(p=>p.id==socketId )) return room;
  }
  return null;
}

// Starts the game: fresh words, a new imposter, then the word-reveal countdown.
// Called once when the host starts the game. The word and imposter stay the
// same for every round — only the clues accumulate.
async function startGame(room){
  if(room.players.length<2) return;
  room.phase='word-reveal';
  const pair=await mongo.randomWordPair(room.category);
  room.teamWord=pair[0];
  room.imposterWord=pair[1];
  const idx=crypto.randomInt(room.players.length);
  room.imposterId=room.players[idx].id;
  room.currentRound=1;
  room.votes={};
  room.clues=[];
  room.players.forEach(p=>{
    delete p.hasGivenClue;
    const isImp=p.id==room.imposterId;
    io.to(p.id).emit('role_assigned',{isImposter:isImp,word:isImp?room.imposterWord:room.teamWord});
  });
  io.to(room.id).emit('phase_change',{
    phase:'word-reveal',
    timer:Math.round(WORD_REVEAL_MS/1000),
    currentRound:room.currentRound,
    totalRounds:room.totalRounds,
  });
  setTimeout(()=>{ if(rooms.has(room.code)) startCluePhase(room); },WORD_REVEAL_MS);
}

// Starts a clue phase for the current round. Clues accumulate across rounds.
function startCluePhase(room){
  clearInterval(room.timerInterval);
  room.phase='clue';
  room.timer=60;
  room.players.forEach(p=>{delete p.hasGivenClue;});
  io.to(room.id).emit('phase_change',{phase:'clue',timer:room.timer,currentRound:room.currentRound,totalRounds:room.totalRounds});
  io.to(room.id).emit('players_updated',room.players);
  room.timerInterval = setInterval(()=>{
    room.timer--;
    io.to(room.id).emit('timer_tick',room.timer);
    if(room.timer<=0){
      clearInterval(room.timerInterval);
      afterCluePhase(room);
    }
  },1000);
}

// Called after a clue phase ends: advance to the next round, or start the
// final voting phase once every round has been played.
function afterCluePhase(room){
  if(room.currentRound >= room.totalRounds){
    startVotingPhase(room);
  } else {
    room.currentRound++;
    startCluePhase(room);
  }
}

// Starts the voting phase (called only after the final round's clue phase).
function startVotingPhase(room){
  clearInterval(room.timerInterval);
  room.phase='voting';
  room.votes={};
  room.timer=60;
  io.to(room.id).emit('phase_change',{phase:'voting',timer:room.timer,currentRound:room.currentRound,totalRounds:room.totalRounds});
  io.to(room.id).emit('players_updated',room.players);
  room.timerInterval = setInterval(()=>{
    room.timer--;
    io.to(room.id).emit('timer_tick',room.timer);
    if(room.timer<=0){
      clearInterval(room.timerInterval);
      endGame(room);
    }
  },1000);
}

// Ends the game after the final vote: show results, then reset to lobby.
function endGame(room){
  clearInterval(room.timerInterval);
  room.phase='results';
  const voteCounts={};
  room.players.forEach(p=>voteCounts[p.id]=0);
  Object.values(room.votes).forEach(votedId=>{
    if(voteCounts[votedId]!=null) voteCounts[votedId]++;
  });
  let maxVotes=0,mostVoted=null,ties=[];
  for(const [pid,count] of Object.entries(voteCounts)){
    if(count>maxVotes) {maxVotes=count;mostVoted=pid;ties=[pid];}
    else if(count==maxVotes){ties.push(pid);}
  }
  if(ties.length>1) mostVoted= ties[Math.floor(Math.random()*ties.length)];
  const imposterCaught = mostVoted==room.imposterId;
  const winner = imposterCaught?'team':'imposter';
  room.players.forEach(p=>{
    const wasImposter = p.id==room.imposterId;
    const won = wasImposter ? winner=='imposter' : winner=='team';
    if(won) room.scores[p.id] = (room.scores[p.id]||0) + 1;
  });

  const standings = room.players
    .map(p=>({name:p.name,score:room.scores[p.id]||0}))
    .sort((a,b)=>b.score-a.score);

  io.to(room.id).emit('round_results',{
    imposterId:room.imposterId,
    imposterName:room.players.find(p=>p.id==room.imposterId)?.name,
    mostVotedId:mostVoted,
    mostVotedName:room.players.find(p=>p.id==mostVoted)?.name,
    voteCounts,winner,
    teamWord:room.teamWord,
    imposterWord:room.imposterWord,
    currentRound:room.currentRound,
    totalRounds:room.totalRounds,
    isFinalRound:true,
    scores:standings,
  });
  mongo.saveGame({
    roomCode:room.code,
    winner,
    imposterName:room.players.find(p=>p.id==room.imposterId)?.name,
    teamWord:room.teamWord,
    imposterWord:room.imposterWord,
    round:room.totalRounds,
    totalRounds:room.totalRounds,
    players:room.players.map(p=>{
      const wasImposter = p.id==room.imposterId;
      return {uid:p.uid,name:p.name,wasImposter,won:wasImposter?winner=='imposter':winner=='team'};
    }),
  });

  io.to(room.id).emit('game_over',{scores:standings});
  setTimeout(()=>resetToLobby(room,true),GAME_OVER_DELAY_MS);
}

async function resetToLobby(room,gameFinished=false){
  clearInterval(room.timerInterval);
  room.phase='lobby';
  room.votes={};
  room.clues=[];
  room.imposterId=null;
  room.players.forEach(p=>{p.isReady=false;delete p.hasGivenClue;});
  // Only wipe the round counter and scores once the whole game is finished.
  if(gameFinished){
    room.currentRound=1;
    room.scores={};
  }
  room.teamWord=null;
  room.imposterWord=null;
  io.to(room.id).emit('room_reset',lobbySnapshot(room));
  io.to(room.id).emit('players_updated',room.players);
}

// Think of this as: "every time a new phone opens the app, run this block for them". Everything inside is per-client — the socket variable is that one phone's private line, and socket.id is its unique ID. All the socket.on(...) handlers below register what that client can ask the server to do.
io.on('connection',(socket)=>{
  // fires up whenever a new client establishes a web socket conn with server . here 'connection' is a event name triggered when a handshake succeeds
  console.log('connected',socket.id);

    // here we listen to an event as it is server side, the event here is create_room and as soon as the event happens Socket.io calls the callback which creates a room ,which is a js object about game room
  socket.on('create_room',async({playerName,uid,rounds,category})=>{
    if(getRoomBySocket(socket.id)) return socket.emit('error',{message:'Leave your current room before creating another'});
    if(category != null && !CATEGORIES.includes(category)) return socket.emit('error',{message:'Invalid word category'});
    const name = cleanText(playerName,MAX_NAME);
    if(!name) return socket.emit('error',{message:'Enter a player name'});
    const code = genCode();
    const totalRounds = Math.max(1, Math.min(10, parseInt(rounds) || 1));
    const room = {
      id:code,
      code,hostId:socket.id,
      players:[{id:socket.id,uid:uid||null,name:name,isReady:false}],
      phase:'lobby',
      category:category || DEFAULT_CATEGORY,
      teamWord:null,imposterWord:null,
      imposterId:null,
      votes:{},
      clues:[],
      timer:0,
      timerInterval:null,
      totalRounds,
      currentRound:1,
      scores:{},
    };
    rooms.set(code,room);
    mongo.saveRoom(room);
    // as rooms is a Map it stores the code:room as a key value pair
    socket.join(code),
    // After socket.join(code), that socket belongs to the Socket.IO room identified by that code.
    io.to(code).emit('room_created',lobbySnapshot(room));
    // it broadcasts the 'room_created' event and its room data exclusively to all sockets(users) that have joined the room named code
    // here io.to(code) creates a virtual channel so when brodacasted it doesn't go out and interfer with other channels

    console.log('room created',code);
   });

   socket.on('join_room',({roomId,playerName,uid})=>{
    if(getRoomBySocket(socket.id)) return socket.emit('error',{message:'You are already in a room'});
    const room = rooms.get(String(roomId || '').toUpperCase());
    if(!room) return socket.emit('error',{message:'Room not found'});
    if(room.phase!='lobby') return socket.emit('error',{message:'Game Already started'});
    // UID is currently provided by the client and is NOT verified by Firebase Admin.
    // Use it only to prevent accidental duplicate seats, never as an authorization check.
    if(uid && room.players.some(p=>p.uid === uid)) {
      return socket.emit('error',{message:'This account is already in this room'});
    }
    if(room.players.length>=10) return socket.emit("error",{message:'Room already full'});
    room.players.push({id:socket.id,uid:uid||null,name:cleanText(playerName,MAX_NAME) || 'Player',isReady:false});
    socket.join(room.code);
    socket.emit('room_joined',lobbySnapshot(room));
    io.to(room.code).emit('players_updated',room.players);
   });

   socket.on('set_category',({category})=>{
     const room = getRoomBySocket(socket.id);
     if(!room || room.hostId!==socket.id || room.phase!=='lobby')
       return socket.emit('error',{message:'Only the host can change category in the lobby'});
     if(!CATEGORIES.includes(category))
       return socket.emit('error',{message:'Invalid word category'});
     room.category=category;
     io.to(room.id).emit('category_updated',{category});
   });

  socket.on('leave_room',()=>{
    for(const [code,room] of rooms){
      if(!room.players.some(p=>p.id==socket.id)) continue;
      room.players = room.players.filter(p=>p.id != socket.id);
      socket.leave(code);
      if(room.players.length===0){ clearInterval(room.timerInterval); rooms.delete(code); mongo.deleteRoom(code); }
      else{
        if(room.hostId==socket.id) room.hostId=room.players[0].id;
        io.to(code).emit('players_updated',room.players);
        io.to(code).emit('host_changed',{hostId:room.hostId});
      }
    }
  });

  socket.on('toggle_ready',()=>{
    const room = getRoomBySocket(socket.id);
    if(room && room.phase=='lobby'){
      const p = room.players.find(x=>x.id==socket.id);
      if(p) {
        p.isReady = !p.isReady ;
        io.to(room.id).emit('players_updated',room.players);
      }
    }
  });

  socket.on('start_game',()=>{
    const room = getRoomBySocket(socket.id);
    if(!room || room.hostId != socket.id) return;
    if(room.phase!=='lobby') return socket.emit('error',{message:'A round is already in progress'});
    if(room.players.length<2) return socket.emit('error',{message:'Need at least 2 players'});
    if(room.currentRound > room.totalRounds) return socket.emit('error',{message:'All rounds completed'});

    startGame(room);
  });

  socket.on('submit_clue',({clue},ack)=>{
    const reply = typeof ack === 'function' ? ack : ()=>{};
    const room = getRoomBySocket(socket.id);
    if(!room || room.phase!=='clue') return reply({ok:false,message:'Clue phase has ended or you are no longer in this room'});
    const player=room.players.find(p=>p.id===socket.id);
    if(!player||player.hasGivenClue) return reply({ok:false,message:'You already sent a clue this round'});
    if(typeof clue !== 'string' || !clue.trim()) return reply({ok:false,message:'Enter a clue first'});
    player.hasGivenClue=true;
    room.clues.push({playerId:socket.id,playerName:player.name,clue:cleanText(clue,MAX_CLUE),round:room.currentRound});
    io.to(room.id).emit('clue_submitted',room.clues);
    io.to(room.id).emit('players_updated',room.players);
    reply({ok:true,clues:room.clues});
    // Everyone has clued in: skip the rest of the timer and advance.
    if(room.players.length>0 && room.players.every(p=>p.hasGivenClue)){
      afterCluePhase(room);
    }
  })

  socket.on('submit_vote',({votedPlayerId})=>{
    const room=getRoomBySocket(socket.id);
    if(!room||room.phase!=='voting') return;
    if(room.votes[socket.id]) return;
    // Reject votes for anything that is not a player currently in this room.
    if(typeof votedPlayerId!=='string' || !room.players.some(p=>p.id===votedPlayerId)) return;
    room.votes[socket.id]=votedPlayerId;
    io.to(room.id).emit('votes_updated',{
      votesCast:Object.keys(room.votes).length,
      totalPlayers:room.players.length,
      hasVoted:true,
    });
    if(Object.keys(room.votes).length===room.players.length){
      endGame(room);
    }
  });


  socket.on('disconnect',()=>{
    console.log('disconnected',socket.id);
    for(const [code,room] of rooms){
      room.players = room.players.filter(p=>p.id != socket.id);
      if(room.players.length===0) { clearInterval(room.timerInterval); rooms.delete(code); mongo.deleteRoom(code); }
      else io.to(code).emit('players_updated',room.players);
    }
  });


})

const PORT = process.env.PORT || 3000;
mongo.connect().finally(()=>{
  server.listen(PORT,'0.0.0.0',()=> console.log('Server running on port '+PORT));
  wordSource.start();
});
