import json
exec(open('asc/setup.py').read().split("L=json.load")[0])
aid=g('/v1/apps?filter[bundleId]=com.mesharimax78.azm')['data'][0]['id']
av=g(f'/v1/apps/{aid}/appAvailabilityV2')['data'];avid=av['id']
p=f'/v2/appAvailabilities/{avid}/territoryAvailabilities?limit=200&include=territory';chn=None
while p:
    r=g(p)
    for t in r['data']:
        if t['relationships']['territory']['data']['id']=='CHN': chn=t
    n=r.get('links',{}).get('next');p=n.replace(B,'') if n else None
if chn and chn['attributes'].get('available'):
    req('PATCH',f"/v1/territoryAvailabilities/{chn['id']}",{'data':{'type':'territoryAvailabilities','id':chn['id'],'attributes':{'available':False}}})
print('CHN',chn and chn['attributes'])
ver=[v for v in g(f'/v1/apps/{aid}/appStoreVersions')['data'] if v['attributes']['appStoreState']=='PREPARE_FOR_SUBMISSION'][0];vid=ver['id']
subs=g(f'/v1/reviewSubmissions?filter[app]={aid}&filter[state]=READY_FOR_REVIEW')['data']
sid=subs[0]['id'] if subs else req('POST','/v1/reviewSubmissions',{'data':{'type':'reviewSubmissions','attributes':{'platform':'IOS'},'relationships':{'app':{'data':{'type':'apps','id':aid}}}}})['data']['id']
items=g(f'/v1/reviewSubmissions/{sid}/items')['data']
if not items: req('POST','/v1/reviewSubmissionItems',{'data':{'type':'reviewSubmissionItems','relationships':{'reviewSubmission':{'data':{'type':'reviewSubmissions','id':sid}},'appStoreVersion':{'data':{'type':'appStoreVersions','id':vid}}}}})
req('PATCH',f'/v1/reviewSubmissions/{sid}',{'data':{'type':'reviewSubmissions','id':sid,'attributes':{'submitted':True}}})
import time;time.sleep(5)
print('SUBMISSION',g(f'/v1/reviewSubmissions/{sid}')['data']['attributes'])
print('VERSION',g(f'/v1/appStoreVersions/{vid}')['data']['attributes']['appStoreState'])
