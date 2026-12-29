// اختبارات أمان القواعد (من الفحص الأمني): كل ثغرة مؤكدة لها اختبار يثبت
// أنها مسدودة، واختبار للاستخدام الطبيعي كي لا تكسر القواعد التطبيق.
// التشغيل: cd tool/rules_test && npm install && npm test
import {initializeTestEnvironment, assertFails, assertSucceeds} from '@firebase/rules-unit-testing';
import {doc,setDoc,updateDoc,Timestamp} from 'firebase/firestore';
import {ref,uploadString,getBytes,listAll} from 'firebase/storage';
import {readFileSync} from 'fs';
import crypto from 'crypto';
const env = await initializeTestEnvironment({projectId:'demo-maak',
  firestore:{rules:readFileSync(new URL('../../firestore.rules', import.meta.url),'utf8')},
  storage:{rules:readFileSync(new URL('../../storage.rules', import.meta.url),'utf8')}});
let pass=0, fail=0;
const t = async (name, p) => { try{ await p; pass++; console.log('PASS',name);}catch(e){fail++; console.log('FAIL',name,e.message.slice(0,150));} };
await env.withSecurityRulesDisabled(async c=>{
  const db=c.firestore();
  await setDoc(doc(db,'admins/admin'),{});
  await setDoc(doc(db,'users/owner'),{fullName:'Owner',accountType:'station_owner',city:'a',region:'b'});
  await setDoc(doc(db,'users/cust'),{fullName:'Cust',accountType:'customer',city:'a',region:'b'});
  await setDoc(doc(db,'stations/owner'),{ownerId:'owner',name:'S',isVerified:false,blocked:false,rating:0,ratingCount:0});
  await setDoc(doc(db,'orders/o1'),{customerId:'cust',stationId:'owner',status:'delivered',total:100});
  await setDoc(doc(db,'orders/o2'),{customerId:'cust',stationId:'owner',status:'pending',total:50});
  await setDoc(doc(db,'orders/o3'),{customerId:'cust',stationId:'owner',status:'arrived',total:50});
  await setDoc(doc(db,'plans/p1'),{price:10,durationMonths:1,active:true});
  await setDoc(doc(db,'subscriptions/s1'),{ownerId:'owner',planId:'p1',price:10,durationMonths:1,status:'active',autoRenew:false,expiresAt:Timestamp.now()});
  await uploadString(ref(c.storage(),'stations/owner/kyc/id.jpg'),'x',undefined,{contentType:'image/jpeg'});
  await uploadString(ref(c.storage(),'products/old.jpg'),'x',undefined,{contentType:'image/jpeg'});
});
const owner = env.authenticatedContext('owner').firestore();
const cust = env.authenticatedContext('cust').firestore();
const admin = env.authenticatedContext('admin').firestore();
// stations
await t('owner cannot set own commissionRate', assertFails(updateDoc(doc(owner,'stations/owner'),{commissionRate:0})));
await t('owner cannot set rating', assertFails(updateDoc(doc(owner,'stations/owner'),{rating:5})));
await t('owner cannot approve own review', assertFails(updateDoc(doc(owner,'stations/owner'),{reviewStatus:'approved'})));
await t('owner cannot write ID url on public doc', assertFails(updateDoc(doc(owner,'stations/owner'),{idImageUrl:'https://x'})));
await t('owner can edit name', assertSucceeds(setDoc(doc(owner,'stations/owner'),{name:'New',ownerId:'owner'},{merge:true})));
await t('admin can set commissionRate', assertSucceeds(updateDoc(doc(admin,'stations/owner'),{commissionRate:0.05})));
// kyc private
await t('owner writes private kyc', assertSucceeds(setDoc(doc(owner,'stations/owner/private/kyc'),{idImageUrl:'https://x'},{merge:true})));
await t('customer cannot read private kyc', assertFails(import('firebase/firestore').then(m=>m.getDoc(doc(cust,'stations/owner/private/kyc')))));
await t('admin reads private kyc', assertSucceeds(import('firebase/firestore').then(m=>m.getDoc(doc(admin,'stations/owner/private/kyc')))));
// orders
await t('owner cannot zero delivered total', assertFails(updateDoc(doc(owner,'orders/o1'),{total:0})));
await t('owner cannot flag isTest', assertFails(updateDoc(doc(owner,'orders/o1'),{isTest:true})));
await t('owner can move pending to preparing', assertSucceeds(updateDoc(doc(owner,'orders/o2'),{status:'preparing'})));
await t('customer cannot change total while confirming', assertFails(updateDoc(doc(cust,'orders/o3'),{status:'delivered',total:1})));
await t('customer confirms delivery', assertSucceeds(updateDoc(doc(cust,'orders/o3'),{status:'delivered',deliveredBy:'customer'})));
// subscriptions
const far = Timestamp.fromDate(new Date(Date.now()+365*864e5*10));
const ok = Timestamp.fromDate(new Date(Date.now()+30*864e5));
await t('owner cannot self-grant 10y', assertFails(setDoc(doc(owner,'subscriptions/x'),{ownerId:'owner',planId:'p1',price:10,durationMonths:1,status:'active',expiresAt:far})));
await t('owner cannot pay 0', assertFails(setDoc(doc(owner,'subscriptions/y'),{ownerId:'owner',planId:'p1',price:0,durationMonths:1,status:'active',expiresAt:ok})));
await t('owner subscribes normally', assertSucceeds(setDoc(doc(owner,'subscriptions/z'),{ownerId:'owner',planId:'p1',price:10.0,durationMonths:1,status:'active',autoRenew:false,expiresAt:ok})));
await t('owner cannot extend expiry', assertFails(updateDoc(doc(owner,'subscriptions/s1'),{expiresAt:far})));
await t('owner toggles autoRenew', assertSucceeds(updateDoc(doc(owner,'subscriptions/s1'),{autoRenew:true})));
// phone index
const fp = p=>crypto.createHash('sha256').update(p).digest('hex');
await t('email user cannot squat a phone', assertFails(setDoc(doc(cust,'phone_index/'+fp('+962790000000')),{uid:'cust'})));
const ph = env.authenticatedContext('ph',{phone_number:'+962791111111'}).firestore();
await t('phone user registers own number', assertSucceeds(setDoc(doc(ph,'phone_index/'+fp('+962791111111')),{uid:'ph'})));
await t('phone user cannot register other number', assertFails(setDoc(doc(ph,'phone_index/'+fp('+962792222222')),{uid:'ph'})));
// in-app alerts history (moves with the account to a new phone)
const alertDoc = {kind:'general',title:'T',body:'B',createdAt:'2026-12-04T12:00:00.000',at:Timestamp.now(),read:false};
await t('user writes own alert', assertSucceeds(setDoc(doc(cust,'users/cust/alerts/a1'),alertDoc)));
await t('user reads own alerts', assertSucceeds(import('firebase/firestore').then(m=>m.getDocs(m.collection(cust,'users/cust/alerts')))));
await t('user marks own alert read', assertSucceeds(updateDoc(doc(cust,'users/cust/alerts/a1'),{read:true})));
await t('other user cannot read alerts', assertFails(import('firebase/firestore').then(m=>m.getDocs(m.collection(owner,'users/cust/alerts')))));
await t('other user cannot plant an alert', assertFails(setDoc(doc(owner,'users/cust/alerts/x'),alertDoc)));
await t('alert rejects unknown fields', assertFails(setDoc(doc(cust,'users/cust/alerts/a2'),{...alertDoc,evil:1})));
await t('user deletes own alert', assertSucceeds(import('firebase/firestore').then(m=>m.deleteDoc(doc(cust,'users/cust/alerts/a1')))));
// ───── فصل الأدوار والهوية (مراجعة المصادقة قبل الإطلاق) ─────
await env.withSecurityRulesDisabled(async c=>{
  const db=c.firestore();
  await setDoc(doc(db,'users/vown'),{fullName:'Verified Owner',accountType:'station_owner',city:'a',region:'b',stationId:'vown'});
  await setDoc(doc(db,'stations/vown'),{ownerId:'vown',name:'V',isVerified:true,blocked:false,rating:0,ratingCount:0,isOpen:true});
  await setDoc(doc(db,'users/bown'),{fullName:'Blocked Station',accountType:'station_owner',city:'a',region:'b'});
  await setDoc(doc(db,'stations/bown'),{ownerId:'bown',name:'B',isVerified:true,blocked:true,rating:0,ratingCount:0,isOpen:false});
});
const profile = (type, extra={}) => ({fullName:'New Person',accountType:type,city:'a',district:'d',region:'b',...extra});
const newStation = uid => ({ownerId:uid,name:'X',isVerified:false,blocked:false,rating:0,ratingCount:0});
const order = st => ({customerId:'cust',stationId:st,status:'pending',total:5,items:[]});
// حساب برقم أو بريد ينشئ ملفاً (تأكيد البريد اختياري)، لا جلسة مجهولة
const unverifiedEmail = env.authenticatedContext('ue',{email:'x@example.com',email_verified:false}).firestore();
const verifiedEmail = env.authenticatedContext('ve',{email:'y@example.com',email_verified:true}).firestore();
const phoneUser = env.authenticatedContext('pu',{phone_number:'+962793333333'}).firestore();
await t('unconfirmed email creates its own profile', assertSucceeds(setDoc(doc(unverifiedEmail,'users/ue'),profile('customer'))));
await t('unconfirmed email cannot create someone else\'s profile', assertFails(setDoc(doc(unverifiedEmail,'users/ue2'),profile('customer'))));
await t('anonymous session cannot create a profile', assertFails(setDoc(doc(env.authenticatedContext('anon').firestore(),'users/anon'),profile('customer'))));
await t('verified email creates a customer profile', assertSucceeds(setDoc(doc(verifiedEmail,'users/ve'),profile('customer'))));
await t('verified phone creates a station-owner profile', assertSucceeds(setDoc(doc(phoneUser,'users/pu'),profile('station_owner'))));
await t('profile cannot link to someone else\'s station', assertFails(setDoc(doc(phoneUser,'users/pu'),{stationId:'vown'},{merge:true})));
await t('owner links profile to own station', assertSucceeds(setDoc(doc(phoneUser,'users/pu'),{stationId:'pu'},{merge:true})));
await t('existing owner cannot switch self to customer', assertFails(setDoc(doc(owner,'users/owner'),profile('customer'))));
await t('existing customer cannot switch self to owner', assertFails(setDoc(doc(cust,'users/cust'),profile('station_owner'))));
// محطة قديمة بمعرّف غير uid صاحبها تبقى مربوطة به
await env.withSecurityRulesDisabled(async c=>{ const db=c.firestore();
  await setDoc(doc(db,'users/legacy'),{fullName:'Legacy Owner',accountType:'station_owner',city:'a',region:'b',stationId:'old-id'});
  await setDoc(doc(db,'stations/old-id'),{ownerId:'legacy',name:'L',isVerified:true,blocked:false,rating:0,ratingCount:0}); });
const legacy = env.authenticatedContext('legacy').firestore();
await t('legacy owner still edits own profile', assertSucceeds(updateDoc(doc(legacy,'users/legacy'),{fullName:'Legacy Renamed'})));
await t('legacy owner still edits own station', assertSucceeds(updateDoc(doc(legacy,'stations/old-id'),{name:'L2'})));
await t('existing user without station edits own profile', assertSucceeds(updateDoc(doc(cust,'users/cust'),{fullName:'Cust Renamed'})));
await t('customer cannot subscribe as a station', assertFails(setDoc(doc(cust,'subscriptions/cx'),{ownerId:'cust',planId:'p1',price:10,durationMonths:1,status:'active',autoRenew:false,expiresAt:ok})));
// هوية بلا ملف لا تحصل على صلاحيات
const noProfile = env.authenticatedContext('np',{phone_number:'+962794444444'}).firestore();
await t('identity without profile cannot order', assertFails(setDoc(doc(noProfile,'orders/np1'),{...order('vown'),customerId:'np'})));
await t('identity without profile cannot create a station', assertFails(setDoc(doc(noProfile,'stations/np'),newStation('np'))));
await t('identity without profile cannot open a ticket', assertFails(setDoc(doc(noProfile,'tickets/np1'),{customerId:'np',subject:'s'})));
await t('identity without profile can still index its own number', assertSucceeds(setDoc(doc(noProfile,'phone_index/'+fp('+962794444444')),{uid:'np'})));
// العميل لا ينشئ محطة ولا يديرها
await t('customer cannot create a station', assertFails(setDoc(doc(cust,'stations/cust'),newStation('cust'))));
await t('new owner creates own station', assertSucceeds(setDoc(doc(phoneUser,'stations/pu'),newStation('pu'))));
await env.withSecurityRulesDisabled(async c=>{ await setDoc(doc(c.firestore(),'users/demoted'),{fullName:'Demoted',accountType:'customer',city:'a',region:'b'});
  await setDoc(doc(c.firestore(),'stations/demoted'),{ownerId:'demoted',name:'D',isVerified:true,blocked:false,rating:0,ratingCount:0}); });
const demoted = env.authenticatedContext('demoted').firestore();
await t('customer (admin-demoted) cannot edit a station it still owns', assertFails(updateDoc(doc(demoted,'stations/demoted'),{name:'hack'})));
await t('customer cannot add products to a station', assertFails(setDoc(doc(demoted,'stations/demoted/products/p'),{name:'x',price:1})));
// المحطة المغلقة
const bown = env.authenticatedContext('bown').firestore();
await t('owner cannot reopen a blocked station', assertFails(updateDoc(doc(bown,'stations/bown'),{isOpen:true})));
await t('owner cannot edit products of a blocked station', assertFails(setDoc(doc(bown,'stations/bown/products/p'),{name:'x',price:1})));
const vown = env.authenticatedContext('vown').firestore();
await t('owner of an open station edits it', assertSucceeds(updateDoc(doc(vown,'stations/vown'),{isOpen:false})));
// الطلبات تذهب لمحطات معتمدة فقط
await t('customer orders from a verified station', assertSucceeds(setDoc(doc(cust,'orders/n1'),order('vown'))));
await t('customer cannot order from an unverified station', assertFails(setDoc(doc(cust,'orders/n2'),order('owner'))));
await t('customer cannot order from a blocked station', assertFails(setDoc(doc(cust,'orders/n3'),order('bown'))));
await t('customer cannot order from a missing station', assertFails(setDoc(doc(cust,'orders/n4'),order('nope'))));
await t('admin can still place a test order anywhere', assertSucceeds(setDoc(doc(admin,'orders/n5'),{...order('owner'),isTest:true})));
// storage
const sc = env.authenticatedContext('cust').storage();
const so = env.authenticatedContext('owner').storage();
const sa = env.authenticatedContext('admin').storage();
const sn = env.unauthenticatedContext().storage();
await t('anon cannot read KYC', assertFails(getBytes(ref(sn,'stations/owner/kyc/id.jpg'))));
await t('customer cannot list KYC', assertFails(listAll(ref(sc,'stations/owner/kyc'))));
await t('owner reads own KYC', assertSucceeds(getBytes(ref(so,'stations/owner/kyc/id.jpg'))));
await t('admin reads KYC', assertSucceeds(getBytes(ref(sa,'stations/owner/kyc/id.jpg'))));
await t('customer cannot overwrite legacy product image', assertFails(uploadString(ref(sc,'products/old.jpg'),'y',undefined,{contentType:'image/jpeg'})));
await t('customer cannot write in owner product folder', assertFails(uploadString(ref(sc,'products/owner/a.jpg'),'y',undefined,{contentType:'image/jpeg'})));
await t('owner uploads product image', assertSucceeds(uploadString(ref(so,'products/owner/a.jpg'),'y',undefined,{contentType:'image/jpeg'})));
await t('owner uploads cover', assertSucceeds(uploadString(ref(so,'stations/owner/c.jpg'),'y',undefined,{contentType:'image/jpeg'})));
await t('user uploads own avatar', assertSucceeds(uploadString(ref(sc,'users/cust/avatar/a.jpg'),'y',undefined,{contentType:'image/jpeg'})));
console.log(`\n${pass} passed, ${fail} failed`);
await env.cleanup(); process.exit(fail?1:0);
