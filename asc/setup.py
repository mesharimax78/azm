import os,time,json,hashlib,urllib.request,urllib.error,jwt,sys
key=open('/tmp/k.p8').read()
def tok(): return jwt.encode({'iss':os.environ['ASC_ISSUER_ID'],'iat':int(time.time()),'exp':int(time.time())+1100,'aud':'appstoreconnect-v1'},key,algorithm='ES256',headers={'kid':os.environ['ASC_KEY_ID'],'typ':'JWT'})
B='https://api.appstoreconnect.apple.com'
def req(m,p,body=None,quiet=False):
    r=urllib.request.Request(B+p,data=json.dumps(body).encode() if body is not None else None,method=m,headers={'Authorization':'Bearer '+tok(),'Content-Type':'application/json'})
    try:
        with urllib.request.urlopen(r) as f:
            t=f.read();
            if not quiet and m!='GET': print(m,p,'->',f.status)
            return json.loads(t) if t else {}
    except urllib.error.HTTPError as e:
        b=e.read().decode();print(m,p,'ERR',e.code,b[:700]);return {'err':e.code,'body':b}
g=lambda p:req('GET',p)
L=json.load(open('asc/listing.json'))
aid=g('/v1/apps?filter[bundleId]=com.mesharimax78.azm')['data'][0]['id']
ver=[v for v in g(f'/v1/apps/{aid}/appStoreVersions')['data'] if v['attributes']['appStoreState']=='PREPARE_FOR_SUBMISSION'][0];vid=ver['id']
# 1 content rights
req('PATCH',f'/v1/apps/{aid}',{'data':{'type':'apps','id':aid,'attributes':{'contentRightsDeclaration':'USES_THIRD_PARTY_CONTENT'}}})
# 2 build 156
bid=g(f'/v1/builds?filter[app]={aid}&filter[version]=156')['data'][0]['id']
req('PATCH',f'/v1/appStoreVersions/{vid}/relationships/build',{'data':{'type':'builds','id':bid}})
req('PATCH',f'/v1/appStoreVersions/{vid}',{'data':{'type':'appStoreVersions','id':vid,'attributes':{'copyright':L['copyright'],'releaseType':'MANUAL'}}})
# 3 version localization
loc=g(f'/v1/appStoreVersions/{vid}/appStoreVersionLocalizations')['data'][0];lid=loc['id']
req('PATCH',f'/v1/appStoreVersionLocalizations/{lid}',{'data':{'type':'appStoreVersionLocalizations','id':lid,'attributes':{'description':L['description'],'keywords':L['keywords'],'promotionalText':L['promotionalText'],'supportUrl':L['supportUrl']}}})
# 4 app info: subtitle, privacy url, category, age rating
ai=[a for a in g(f'/v1/apps/{aid}/appInfos')['data'] if a['attributes']['state']!='READY_FOR_DISTRIBUTION'][0];aiid=ai['id']
il=g(f'/v1/appInfos/{aiid}/appInfoLocalizations')['data'][0]
req('PATCH',f"/v1/appInfoLocalizations/{il['id']}",{'data':{'type':'appInfoLocalizations','id':il['id'],'attributes':{'subtitle':L['subtitle'],'privacyPolicyUrl':L['privacyPolicyUrl']}}})
req('PATCH',f'/v1/appInfos/{aiid}',{'data':{'type':'appInfos','id':aiid,'relationships':{'primaryCategory':{'data':{'type':'appCategories','id':'HEALTH_AND_FITNESS'}}}}})
ar=g(f'/v1/appInfos/{aiid}/ageRatingDeclaration')['data'];arid=ar['id']
want={'healthOrWellnessTopics':True,'socialMedia':True,'userGeneratedContent':True}
for k,v in ar['attributes'].items():
    if k in ('kidsAgeBand','ageRatingOverride','ageRatingOverrideV2','koreaAgeRatingOverride','gracRatingClassificationNumber','developerAgeRatingInfoUrl'): continue
    if v is not None and k not in want: continue
    tries=[want[k]] if k in want else [False,'NONE']
    for val in tries+(['FREQUENT'] if k in want else []):
        r=req('PATCH',f'/v1/ageRatingDeclarations/{arid}',{'data':{'type':'ageRatingDeclarations','id':arid,'attributes':{k:val}}},quiet=True)
        if 'err' not in r: print('AGE',k,'=',val);break
print('AGE NOW',{k:v for k,v in g(f'/v1/appInfos/{aiid}/ageRatingDeclaration')['data']['attributes'].items() if v not in (None,False,'NONE')})
print('APPINFO',g(f'/v1/appInfos/{aiid}')['data']['attributes'])
# 5 review details
rd=g(f'/v1/appStoreVersions/{vid}/appStoreReviewDetail').get('data')
attrs={'contactFirstName':'Meshari','contactLastName':'Alharbi','contactPhone':'+966 562899109','contactEmail':'mesharimax78@gmail.com','demoAccountRequired':False,'notes':L['reviewNotes']}
if rd: req('PATCH',f"/v1/appStoreReviewDetails/{rd['id']}",{'data':{'type':'appStoreReviewDetails','id':rd['id'],'attributes':attrs}})
else: req('POST','/v1/appStoreReviewDetails',{'data':{'type':'appStoreReviewDetails','attributes':attrs,'relationships':{'appStoreVersion':{'data':{'type':'appStoreVersions','id':vid}}}}})
# 6 price free
mp=g(f'/v1/appPriceSchedules/{aid}/manualPrices?limit=5')
print('MANUAL PRICES',str(mp)[:300])
if not mp.get('data'):
    pp=g(f'/v1/apps/{aid}/appPricePoints?filter[territory]=USA&limit=5')['data']
    free=[p for p in pp if float(p['attributes']['customerPrice'])==0][0]['id']
    req('POST','/v1/appPriceSchedules',{'data':{'type':'appPriceSchedules','relationships':{'app':{'data':{'type':'apps','id':aid}},'baseTerritory':{'data':{'type':'territories','id':'USA'}},'manualPrices':{'data':[{'type':'appPrices','id':'${p1}'}]}}},'included':[{'type':'appPrices','id':'${p1}','attributes':{'startDate':None},'relationships':{'appPricePoint':{'data':{'type':'appPricePoints','id':free}}}}]})
# 7 availability
av=g(f'/v1/apps/{aid}/appAvailabilityV2')
if 'err' in av:
    ts=[];p='/v1/territories?limit=200'
    while p:
        r=g(p);ts+= [t['id'] for t in r['data']];n=r.get('links',{}).get('next');p=n.replace(B,'') if n else None
    print('territories',len(ts))
    req('POST','/v2/appAvailabilities',{'data':{'type':'appAvailabilities','attributes':{'availableInNewTerritories':True},'relationships':{'app':{'data':{'type':'apps','id':aid}},'territoryAvailabilities':{'data':[{'type':'territoryAvailabilities','id':'${t%d}'%i} for i in range(len(ts))]}}},'included':[{'type':'territoryAvailabilities','id':'${t%d}'%i,'attributes':{'available':True},'relationships':{'territory':{'data':{'type':'territories','id':t}}}} for i,t in enumerate(ts)]})
else: print('AVAIL exists')
# 8 screenshots
for dtype,pre in (('APP_IPHONE_67','final_ph_'),('APP_IPAD_PRO_3GEN_129','final_pad_')):
    sets=g(f'/v1/appStoreVersionLocalizations/{lid}/appScreenshotSets')['data']
    s=[x for x in sets if x['attributes']['screenshotDisplayType']==dtype]
    if s: sid=s[0]['id']
    else: sid=req('POST','/v1/appScreenshotSets',{'data':{'type':'appScreenshotSets','attributes':{'screenshotDisplayType':dtype},'relationships':{'appStoreVersionLocalization':{'data':{'type':'appStoreVersionLocalizations','id':lid}}}}})['data']['id']
    have=g(f'/v1/appScreenshotSets/{sid}/appScreenshots')['data']
    for h in have: req('DELETE',f"/v1/appScreenshots/{h['id']}")
    for i in range(1,7):
        fn=f'asc/shots/{pre}{i}.png';data=open(fn,'rb').read()
        sc=req('POST','/v1/appScreenshots',{'data':{'type':'appScreenshots','attributes':{'fileName':os.path.basename(fn),'fileSize':len(data)},'relationships':{'appScreenshotSet':{'data':{'type':'appScreenshotSets','id':sid}}}}})['data']
        for op in sc['attributes']['uploadOperations']:
            chunk=data[op['offset']:op['offset']+op['length']]
            r=urllib.request.Request(op['url'],data=chunk,method=op['method'],headers={h['name']:h['value'] for h in op['requestHeaders']})
            urllib.request.urlopen(r).read()
        req('PATCH',f"/v1/appScreenshots/{sc['id']}",{'data':{'type':'appScreenshots','id':sc['id'],'attributes':{'uploaded':True,'sourceFileChecksum':hashlib.md5(data).hexdigest()}}},quiet=True)
    time.sleep(15)
    print('SHOTS',dtype,[x['attributes'].get('assetDeliveryState',{}).get('state') for x in g(f'/v1/appScreenshotSets/{sid}/appScreenshots')['data']])
print('VERSION',g(f'/v1/appStoreVersions/{vid}')['data']['attributes'])
print('DONE STAGE1')
