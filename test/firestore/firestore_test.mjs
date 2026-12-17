// Uses synthetic identities and a non-production demo project on loopback only.
import { readFile } from 'node:fs/promises';
import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc, deleteDoc, serverTimestamp, collection,
  getDocs, query, where, writeBatch, getCountFromServer } from 'firebase/firestore';

let env, a, b, art, admin;
const user = (uid, role) => ({
  uid, name: uid, email: uid+'@example.test', phone: '', role, createdAt: serverTimestamp(),
  plan: 'free', isPaid: false, paidAt: null, planDurationDays: 30,
});
const as = uid => env.authenticatedContext(uid, {email: uid+'@example.test'}).firestore();
const put = (db, path, value) => setDoc(doc(db,path), value);
const read = (db,path) => getDoc(doc(db,path));
const trip = uid => ({touristId: uid, title: 'Kochi', createdAt: serverTimestamp(), durationDays: 3});
const stop = (owner, source) => ({
  itineraryId: 'kochi-a', touristId: owner, day: 1, price: 199.50, source, shopName: 'Museum',
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-smart-tourism-rules',
    firestore: { host: '127.0.0.1', port: 8185,
      rules: await readFile(new URL('./firestore.rules',import.meta.url), 'utf8') },
  });
  await env.clearFirestore();
  a = as('alice'); b = as('bob'); art = as('artist'); admin = as('admin');
  await env.withSecurityRulesDisabled(async context => {
    await put(context.firestore(), 'users/admin', user('admin','admin'));
  });
  for (const [db,id,role] of [[a,'alice','tourist'],[b,'bob','tourist'],[art,'artist','artist']]) {
    await assertSucceeds(put(db,'users/'+id, user(id,role)));
  }
});
after(async () => {if (env) await env.cleanup();});

test('profile ownership and public roles', async () => {
  await assertSucceeds(read(a,'users/alice'));
  await assertFails(read(b,'users/alice'));
  await assertFails(put(as('guest'),'users/guest',user('guest','admin')));
  await assertSucceeds(updateDoc(doc(a,'users/alice'),{phone:'9876543210'}));
  await assertFails(updateDoc(doc(a,'users/alice'),{role:'admin'}));
  await assertSucceeds(getCountFromServer(collection(admin,'users')));
});

test('a generated trip and its stops become visible atomically to their owner only', async () => {
  await assertSucceeds(read(a,'itineraries/kochi-a'));
  const batch = writeBatch(a);
  batch.set(doc(a,'itineraries/kochi-a'),trip('alice'));
  batch.set(doc(a,'itinerary_items/planner_a_0'),stop('alice','planner'));
  await assertSucceeds(batch.commit());
  await assertSucceeds(put(b,'itineraries/kochi-b',trip('bob')));
  await assertFails(read(b,'itineraries/kochi-a'));
  await assertSucceeds(read(a,'itinerary_items/manual_a'));
  await assertSucceeds(put(a,'itinerary_items/manual_a',stop('alice','manual')));
  const items = db => getDocs(query(collection(db,'itinerary_items'),where('itineraryId','==','kochi-a')));
  assert.equal((await assertSucceeds(items(a))).size,2);
  await assertFails(items(b));
  await assertFails(deleteDoc(doc(b,'itinerary_items/manual_a')));
  // An invalid replacement must not modify the original trip or manual stop.
  const retry = writeBatch(a);
  retry.update(doc(a,'itineraries/kochi-a'),{title:'Invalid replacement'});
  retry.set(doc(a,'itinerary_items/planner_a_0'),{...stop('alice','planner'),day:4});
  await assertFails(retry.commit());
  assert.equal((await read(a,'itineraries/kochi-a')).data().title,'Kochi');
  assert.equal((await read(a,'itinerary_items/manual_a')).data().price,199.50);
  await assertSucceeds(deleteDoc(doc(a,'itinerary_items/planner_a_0')));
  assert.equal((await items(a)).size,1);
});

test('only the assigned artist decides pending bookings; private profiles stay private', async () => {
  await assertSucceeds(put(art,'marketplace/shop',{
    ownerId:'artist', createdAt:serverTimestamp(), category:'Art', name:'Studio',
    location:'Kochi', latitude:9.9, longitude:76.2, imageUrl:'', price:299.50,
  }));
  const path='booking_requests/request_alice_shop_0';
  await assertSucceeds(read(a,path));
  const request={
    shopId:'shop',shopName:'Studio',artistId:'artist',touristId:'alice',touristName:'alice',
    status:'pending',createdAt:serverTimestamp(),
  };
  await assertFails(put(a,path,request));
  await assertFails(put(a,path,{...request,visitDate:'2028-04-20',visitSlot:'9-10'}));
  await assertFails(put(a,path,{...request,visitDate:'2028-04-31',visitSlot:'afternoon'}));
  await assertSucceeds(put(a,path,{...request,visitDate:'2028-04-20',visitSlot:'afternoon'}));
  const memberCopy = await assertSucceeds(read(art,path));
  assert.equal(memberCopy.data().visitDate,'2028-04-20');
  assert.equal(memberCopy.data().visitSlot,'afternoon');
  await assertFails(read(b,path));
  await assertFails(read(a,'users/artist'));
  await assertFails(updateDoc(doc(a,path), {status:'accepted',decidedAt:serverTimestamp()}));
  await assertFails(updateDoc(doc(art,path),{
    status:'accepted',decidedAt:serverTimestamp(),visitSlot:'evening',
  }));
  await assertSucceeds(updateDoc(doc(art,path),{status:'accepted',decidedAt:serverTimestamp(),
    artistContact:{name:'artist',email:'artist@example.test'}}));
  await assertFails(updateDoc(doc(art,path), {status:'rejected',decidedAt:serverTimestamp()}));
  await assertSucceeds(read(a,path));
});

test('active feedback, role and moderation', async () => {
  const path='feedback_questions/q';
  await assertSucceeds(put(admin,path,{question:'How was your visit?',isActive:true,createdAt:serverTimestamp()}));
  const answer={questionId:'q',userId:'alice',userName:'alice',userRole:'tourist',answer:'Great',rating:5,createdAt:serverTimestamp()};
  await assertSucceeds(put(a,'feedback_answers/a',answer));
  await assertFails(read(b,'feedback_answers/a'));
  await assertSucceeds(read(admin,'feedback_answers/a'));
  await assertSucceeds(updateDoc(doc(admin,path),{isActive:false}));
  await assertFails(put(a,'feedback_answers/late',answer));
});
