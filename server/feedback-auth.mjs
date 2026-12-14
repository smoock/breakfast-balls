import { generateRegistrationOptions, verifyRegistrationResponse, generateAuthenticationOptions, verifyAuthenticationResponse } from '@simplewebauthn/server';
import { hash,token,equal,fail,text } from './feedback.mjs';

const SESSION_SECONDS=7*86400;
export class FeedbackAuth {
  constructor(store,env=process.env) {this.store=store;this.env=env;}
  origin() {
    const raw=this.env.FEEDBACK_ORIGIN;
    if (!raw) fail(503,'setup_required','Feedback administration is not configured.');
    const url=new URL(raw);
    if (url.origin!==raw || (url.protocol!=='https:' && !['localhost','127.0.0.1'].includes(url.hostname))) fail(503,'setup_required','Invalid administration origin.');
    return url;
  }
  async session(cookie='') {
    const match=cookie.match(/(?:^|;\s*)bb_admin=([A-Za-z0-9_-]{43})(?:;|$)/);
    if (!match) return null;
    const session=await this.store.read('session:'+hash(match[1]));
    const owner=session ? await this.store.read('owner') : null;
    return owner && session.epoch===owner.epoch ? session : null;
  }
  async require(cookie) {const session=await this.session(cookie);if(!session)fail(401,'sign_in','Sign in with your owner passkey.');return session;}
  cookie(value,age=SESSION_SECONDS) {return `bb_admin=${value}; Path=/; HttpOnly; SameSite=Strict; Max-Age=${age}${this.origin().protocol==='https:' ? '; Secure' : ''}`;}
  async signIn(owner) {
    const value=token();
    await this.store.save('session:'+hash(value),-1,{revision:0,epoch:owner.epoch},SESSION_SECONDS);
    return {body:{ok:true},cookie:this.cookie(value)};
  }
  async handle(body,cookie,ip) {
    const origin=this.origin();
    if (!await this.store.limit('auth:'+hash(ip),40,900)) fail(429,'rate_limited','Too many sign-in attempts. Try again later.');
    const owner=await this.store.read('owner');
    if (body.op==='session') return {body:{authenticated:!!await this.session(cookie),enrolled:!!owner,pushEnabled:!!this.env.FEEDBACK_VAPID_PUBLIC_KEY}};
    if (body.op==='logout') {
      const match=cookie.match(/(?:^|;\s*)bb_admin=([A-Za-z0-9_-]{43})(?:;|$)/);
      if(match)await this.store.remove('session:'+hash(match[1]));
      return {body:{ok:true},cookie:this.cookie('',0)};
    }
    if (body.op==='register_options') {
      const recovery=body.recovery===true;
      const adding=!!owner && !recovery;
      if (adding) await this.require(cookie);
      else {
        const expected=recovery ? this.env.FEEDBACK_RECOVERY_HASH : this.env.FEEDBACK_SETUP_HASH;
        if (!expected || !equal(hash(text(body.secret,200,20)),expected)) fail(403,'invalid_setup','The setup or recovery code is invalid.');
        if (recovery && (!owner || owner.usedRecoveryHash===expected)) fail(403,'invalid_setup','This recovery code is unavailable. Rotate it from your Mac.');
      }
      if (owner?.credentials.length>=5 && !recovery) fail(400,'too_many_keys','Five passkeys are already registered.');
      const options=await generateRegistrationOptions({rpName:'Breakfast Balls Review',rpID:origin.hostname,userName:'Breakfast Balls owner',
        userID:new TextEncoder().encode('breakfast-balls-owner'),attestationType:'none',supportedAlgorithmIDs:[-7,-257],
        excludeCredentials:recovery ? [] : (owner?.credentials || []).map(c=>({id:c.id,transports:c.transports})),
        authenticatorSelection:{residentKey:'required',userVerification:'required'}});
      const id=token();
      await this.store.save('challenge:'+id,-1,{revision:0,challenge:options.challenge,kind:'register',ownerRevision:owner?.revision ?? -1,
        recovery,adding,recoveryHash:recovery ? this.env.FEEDBACK_RECOVERY_HASH : null},300);
      return {body:{options,challengeId:id}};
    }
    if (body.op==='register_verify') {
      const challenge=await this.challenge(body.challengeId,'register');
      if ((owner?.revision ?? -1)!==challenge.ownerRevision) fail(409,'changed','Owner registration changed. Start again.');
      if(challenge.adding)await this.require(cookie);
      let verified;
      try {verified=await verifyRegistrationResponse({response:body.response,expectedChallenge:challenge.challenge,expectedOrigin:origin.origin,expectedRPID:origin.hostname,requireUserVerification:true,supportedAlgorithmIDs:[-7,-257]});}
      catch {fail(400,'invalid_passkey','Passkey verification failed. Try again.');}
      if (!verified.verified) fail(400,'invalid_passkey','Passkey verification failed.');
      const c=verified.registrationInfo.credential;
      const credential={id:c.id,publicKey:Buffer.from(c.publicKey).toString('base64url'),counter:c.counter,transports:c.transports || []};
      const next={revision:(owner?.revision ?? -1)+1,epoch:challenge.recovery ? token() : owner?.epoch || token(),
        credentials:challenge.recovery ? [credential] : [...(owner?.credentials || []),credential],
        usedRecoveryHash:challenge.recovery ? challenge.recoveryHash : owner?.usedRecoveryHash || null};
      if (!await this.store.save('owner',owner?.revision ?? -1,next)) fail(409,'changed','Registration changed. Start again.');
      return this.signIn(next);
    }
    if (body.op==='login_options') {
      if(!owner)fail(409,'enroll_first','Set up the owner passkey first.');
      const options=await generateAuthenticationOptions({rpID:origin.hostname,userVerification:'required',allowCredentials:owner.credentials.map(c=>({id:c.id,transports:c.transports}))});
      const id=token();await this.store.save('challenge:'+id,-1,{revision:0,challenge:options.challenge,kind:'login',epoch:owner.epoch},300);
      return {body:{options,challengeId:id}};
    }
    if (body.op==='login_verify') {
      const challenge=await this.challenge(body.challengeId,'login');
      if(!owner || owner.epoch!==challenge.epoch)fail(401,'invalid_passkey','Passkey registration changed.');
      const credential=owner.credentials.find(c=>c.id===body.response?.id);
      if(!credential)fail(401,'invalid_passkey','Unknown owner passkey.');
      let result;
      try {result=await verifyAuthenticationResponse({response:body.response,expectedChallenge:challenge.challenge,expectedOrigin:origin.origin,expectedRPID:origin.hostname,
        credential:{...credential,publicKey:new Uint8Array(Buffer.from(credential.publicKey,'base64url'))},requireUserVerification:true});}
      catch {fail(401,'invalid_passkey','Passkey verification failed. Try again.');}
      if(!result.verified)fail(401,'invalid_passkey','Passkey verification failed.');
      credential.counter=result.authenticationInfo.newCounter;
      const next={...owner,revision:owner.revision+1};
      if(!await this.store.save('owner',owner.revision,next))fail(409,'changed','Sign-in changed. Try again.');
      return this.signIn(next);
    }
    fail(400,'invalid_action','Unknown authentication action.');
  }
  async challenge(id,kind) {
    if(!/^[A-Za-z0-9_-]{43}$/.test(id || ''))fail(400,'invalid_challenge','Invalid sign-in challenge.');
    const value=await this.store.take('challenge:'+id);
    if(!value || value.kind!==kind)fail(400,'expired_challenge','This sign-in request expired. Start again.');
    return value;
  }
}
