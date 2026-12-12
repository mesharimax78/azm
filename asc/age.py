import re,json
exec(open('asc/setup.py').read().split("L=json.load")[0])
aid=g('/v1/apps?filter[bundleId]=com.mesharimax78.azm')['data'][0]['id']
ai=[a for a in g(f'/v1/apps/{aid}/appInfos')['data'] if a['attributes']['state']!='READY_FOR_DISTRIBUTION'][0];aiid=ai['id']
ar=g(f'/v1/appInfos/{aiid}/ageRatingDeclaration')['data'];arid=ar['id']
SKIP={'kidsAgeBand','ageRatingOverride','ageRatingOverrideV2','koreaAgeRatingOverride','gracRatingClassificationNumber','developerAgeRatingInfoUrl'}
want={'healthOrWellnessTopics':True,'socialMedia':True,'userGeneratedContent':True}
attrs={k:(want.get(k,False)) for k in ar['attributes'] if k not in SKIP}
for it in range(12):
    r=req('PATCH',f'/v1/ageRatingDeclarations/{arid}',{'data':{'type':'ageRatingDeclarations','id':arid,'attributes':attrs}},quiet=True)
    if 'err' not in r: print('AGE OK',it);break
    ch=0
    for m in re.finditer(r"attribute '(\w+)'\. Expected a (BOOLEAN|STRING)",r['body']):
        k,t=m.groups();v=want.get(k)
        attrs[k]=(bool(v) if t=='BOOLEAN' else ('INFREQUENT' if v else 'NONE'));ch+=1
    for m in re.finditer(r"'(\w+)' is not a valid value for the attribute '(\w+)'. Expected one of: ([^\"]+)",r['body']):
        pass
    if not ch: print('STUCK',r['body'][:800]);break
print('AGE NOW',{k:v for k,v in g(f'/v1/appInfos/{aiid}/ageRatingDeclaration')['data']['attributes'].items() if v not in (None,False,'NONE')})
print('RATING',g(f'/v1/appInfos/{aiid}')['data']['attributes'].get('appStoreAgeRating'))
