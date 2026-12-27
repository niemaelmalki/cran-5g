const count = Number(process.env.UE_COUNT || '3');
if (!Number.isInteger(count) || count < 1 || count > 5) throw Error('UE_COUNT invalide');
const d = db.getSiblingDB('open5gs');
const bw = () => ({value:NumberInt(100),unit:NumberInt(2)});
for (let i=1;i<=count;i++) {
  const imsi='00101000000000'+i;
  const profile={
    schema_version:NumberInt(1), imsi, msisdn:[], imeisv:[],
    mme_host:[], mme_realm:[], purge_flag:[],
    slice:[{sst:NumberInt(1), default_indicator:true, _id:new ObjectId(),
      session:[{name:'internet',type:NumberInt(1),_id:new ObjectId(),pcc_rule:[],
        qos:{index:NumberInt(9),arp:{priority_level:NumberInt(8),pre_emption_capability:NumberInt(1),pre_emption_vulnerability:NumberInt(2)}},
        ambr:{uplink:bw(),downlink:bw()}}]}],
    security:{k:'465B5CE8B199B49FAA5F0A2EE238A6BC',opc:'E8ED289DEBA952E4283B54E88E6183CA',op:null,amf:'8000',sqn:NumberLong(0)},
    ambr:{uplink:bw(),downlink:bw()},access_restriction_data:NumberInt(32),
    network_access_mode:NumberInt(0),subscriber_status:NumberInt(0),
    operator_determined_barring:NumberInt(0),subscribed_rau_tau_timer:NumberInt(12),__v:NumberInt(0)
  };
  const existing=d.subscribers.findOne({imsi});
  if(existing && (existing.security.k!==profile.security.k || existing.security.opc!==profile.security.opc)) throw Error('Profil divergent: '+imsi);
  d.subscribers.updateOne({imsi},{$setOnInsert:profile},{upsert:true});
  print('Abonne present : '+imsi);
}
