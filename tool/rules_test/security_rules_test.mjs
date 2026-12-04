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
