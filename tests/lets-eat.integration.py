"""Requires a temporary enrolled learner session; never prints tokens or passwords."""
import asyncio,json,os,re,urllib.request,urllib.error
from pathlib import Path
from playwright.async_api import async_playwright,expect
from lovable_playwright_defaults import signed_in_context
UNIT='7e76b4ae-2edb-52db-995b-51b8daa48ac1'
COURSE='6464db55-6011-4384-acb1-deeac22968a7'
SESSION=json.load(open(os.environ.get('LOVABLE_SESSION_FILE','/root/.cache/lovable-auth/session.json')))
ENV=dict(re.findall(r'^(VITE_[A-Z_]+)=["\']?([^"\'\n]+)',Path('.env').read_text(),re.M))
def api(path,body=None,anon=False):
 headers={'apikey':ENV['VITE_SUPABASE_PUBLISHABLE_KEY'],'Content-Type':'application/json'}
 if not anon:headers['Authorization']='Bearer '+SESSION['access_token']
 req=urllib.request.Request(ENV['VITE_SUPABASE_URL']+'/rest/v1/'+path,data=json.dumps(body).encode() if body is not None else None,headers=headers)
 try:
  with urllib.request.urlopen(req) as r:return r.status,json.load(r)
 except urllib.error.HTTPError as e:return e.code,None
async def main():
 assert api('unit_answer_keys?select=*')[1]==[], 'Learner key exposure'
 assert api('unit_teacher_resources?select=*')[1]==[], 'Learner guide/key exposure'
 assert api('unit_answer_keys?select=*',anon=True)[1] in ([],None), 'Anonymous key exposure'
 status,lessons=api('unit_lessons?unit_id=eq.'+UNIT+'&select=*&order=position')
 assert status==200 and len(lessons)==5
 assert api('rpc/complete_unit_lesson',{'_lesson_id':lessons[4]['id']})[0]>=400, 'Sequence bypass'
 es=api('exercises?unit_lesson_id=in.('+','.join(l['id'] for l in lessons)+')&select=*')[1]
 assert len(es)==13
 assert all('correct' not in json.dumps(e['content']) and 'blanks' not in json.dumps(e['content']) for e in es),'Embedded key exposure'
 expected={
 'Food Words — quick check':[0,0], 'Match food words to descriptions':[[4,5,6,2,1,7,0,3]],
 'Lunch talk — quick check':[0], 'That sounds good!':[['sounds']],
 'Put the lunch dialogue in order':[["I'm hungry!","What's for lunch?","Soup and a salad.","That sounds good!"]],
 'Want and need — choose the form':[0,0,1], 'Lesson 4 — choose':[1,0,0,1],
 'Practice B — a, an, some, any':[1,0,0,1,0,1], 'Reading — Mia':[0,0,1,0,0],
 'Reading — Ben: true or false':[True,False,True,False,True], 'Listening comprehension':[0,0,0,1],
 'Unit 1 quiz — choose':[1,0,0,1], 'Unit 1 quiz — Ben':[True]}
 print('PASS: enrollment, five lessons, 13 activities, hidden keys, anonymous denial and sequential completion guard.')
 async with async_playwright() as p:
  browser=await p.chromium.launch(headless=True)
  ctx=await signed_in_context(browser,viewport={'width':1280,'height':1800});page=await ctx.new_page()
  page.on('pageerror',lambda e:print('PAGEERROR:',e))
  try:
   await page.goto(f'http://localhost:8080/courses/{COURSE}/units/{UNIT}',wait_until='domcontentloaded')
   await expect(page.get_by_role('heading',name="Let's Eat!",exact=True)).to_be_visible()
   for l in lessons:
    link=page.get_by_role('navigation',name='Unit lessons',exact=True).get_by_role('link',name=re.compile('^'+re.escape(str(l['position'])+'. '+l['title'])))
    await link.click()
    await expect(page.get_by_role('heading',name=l['title'],exact=True)).to_be_visible()
    for e in [x for x in es if x['unit_lesson_id']==l['id']]:
     section=page.locator('section').filter(has=page.get_by_role('heading',name=e['title'],exact=True))
     for i,q in enumerate(e['content']['questions']):
      a=expected[e['title']][i]
      if e['type']=='mcq':await section.get_by_role('radio',name=q['question']+' '+q['options'][a],exact=True).check()
      elif e['type']=='true_false':
       card=section.locator('div.bg-card').filter(has_text=q['statement'])
       await card.get_by_role('button',name='True ✓' if a else 'False ✗',exact=True).click()
      elif e['type']=='fill_blank':await section.get_by_role('textbox',name=q['text']+' blank 1',exact=True).fill(a[0])
      elif e['type']=='matching':
       for word,idx in zip(q['left'],a):await section.get_by_role('combobox',name='Match '+word,exact=True).select_option(str(idx))
      elif e['type']=='ordering':
       for sentence in a:await section.get_by_role('button',name=sentence,exact=True).click()
     await section.get_by_role('button',name='Submit answers',exact=True).click()
     await expect(section.get_by_role('heading',name=re.compile('Excellent!'))).to_be_visible()
     saved=api('exercise_submissions?exercise_id=eq.'+e['id']+'&student_id=eq.'+SESSION['user_id']+'&select=score,max_score&order=submitted_at.desc&limit=1')[1]
     assert saved[0]['score']==saved[0]['max_score']
     if e['title']=='Food Words — quick check':
      await section.get_by_role('button',name='Try again',exact=True).click()
      for q in e['content']['questions']:await section.get_by_role('radio',name=q['question']+' '+q['options'][0],exact=True).check()
      await section.get_by_role('button',name='Submit answers',exact=True).click()
      await expect(section.get_by_role('heading',name=re.compile('Excellent!'))).to_be_visible()
    if l['content'].get('writing'):
     await page.get_by_label('Your writing',exact=True).fill("I want a fruit salad. I need a banana. I have some milk. I don't need any onions.")
     await page.get_by_role('button',name='Save writing',exact=True).click()
     await expect(page.get_by_text('Writing saved for teacher review.',exact=True)).to_be_visible()
    await page.get_by_role('button',name='Complete lesson',exact=True).click()
    await expect(page.get_by_role('button',name='✓ Lesson completed',exact=True)).to_be_visible()
    print('PASS: learner activities, saved scores and completion for lesson',l['position'])
   await page.reload(wait_until='domcontentloaded')
   await expect(page.get_by_text('Unit progress: 5/5 lessons',exact=True)).to_be_visible()
   await expect(page.get_by_text('Unit quiz — latest saved result: 5/5',exact=True)).to_be_visible()
   await page.screenshot(path='/tmp/lets-eat-learner.png')
   await page.set_viewport_size({'width':390,'height':844})
   await expect(page.get_by_role('heading',name="Let's Eat!",exact=True)).to_be_visible()
   assert await page.evaluate('document.documentElement.scrollWidth<=window.innerWidth'), 'Mobile horizontal overflow'
   await page.goto(f'http://localhost:8080/teach/units/{UNIT}',wait_until='domcontentloaded')
   await expect(page).to_have_url(re.compile('/(adults|kids)$'))
   print('PASS: retries, saved writing, reload-persistent 5/5 progress, final quiz 5/5, mobile width and teacher denial.')
  except Exception:
   print('FAILED',page.url);print(await page.locator('body').aria_snapshot());raise
  await browser.close()
asyncio.run(main())
