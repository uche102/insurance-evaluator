import http from "node:http";
import { DevelopmentEvidenceProvider } from "./evidenceProvider.js";
import { validateHistoricalSources } from "./evidenceProvider.js";
import { loadConfig } from "./config.js";
import { GenLayerWorkflow } from "./genlayerClient.js";
const provider = process.env.EVIDENCE_PROVIDER_MODE === "development" ? new DevelopmentEvidenceProvider() : undefined;
let configError="";
const config = (() => { try { return loadConfig(); } catch (error) { configError=error instanceof Error?error.message:"invalid configuration"; return undefined; } })();
const workflow = config ? new GenLayerWorkflow(config) : undefined;
const json = (res: http.ServerResponse, status: number, body: unknown) => { res.statusCode = status; res.setHeader("content-type", "application/json"); res.end(JSON.stringify(body)); };
async function body(req:http.IncomingMessage):Promise<any>{let data="";for await(const chunk of req)data+=chunk;if(data.length>200000)throw new Error("request too large");return JSON.parse(data||"{}");}
const server = http.createServer(async (req,res) => {
  res.setHeader("access-control-allow-origin", process.env.CORS_ORIGIN || "*"); res.setHeader("access-control-allow-headers", "content-type"); res.setHeader("access-control-allow-methods", "GET,POST,OPTIONS"); if(req.method === "OPTIONS") return json(res,204,{});
  if (req.url === "/health") return json(res, 200, {ok:true, evidenceMode:process.env.EVIDENCE_PROVIDER_MODE||"genlayer", mode:"studionet-evaluation-only", configured:Boolean(config)});
  if (req.url === "/ready") return config && workflow ? json(res,200,{ready:true}) : json(res,503,{ready:false,error:configError||"backend configuration incomplete"});
  if (req.url === "/dev/evidence" && provider) return json(res, 200, {warning:"DEVELOPMENT-ONLY; never used for payout authorization", evidence:await provider.getEvidence([])});
  if (req.url === "/api/config") return json(res, 200, config ? {networkPreset:config.networkPreset,chainId:config.genlayerChainId,settlementMode:config.settlementMode,settlementAvailable:false,intelligentContract:config.intelligentContractAddress} : {configured:false});
  if (req.url === "/api/authorization-rules") return json(res, 200, {approvedOnly:true, requiresFinalizedGenLayerDecision:true, developmentEvidenceCanAuthorize:false, relayerCanInventApproval:false});
  const match = req.url?.match(/^\/api\/claims\/([^/]+)\/status$/);
  if (match && workflow) { try { return json(res, 200, await workflow.refresh(match[1])); } catch (error) { return json(res, 404, {error:String(error)}); } }
  if (req.method === "POST" && req.url === "/api/claims/evaluate" && workflow) { try { const input=await body(req); if(typeof input.claimId!=="string"||typeof input.policyJson!=="string"||typeof input.claimJson!=="string"||typeof input.expiry!=="number") return json(res,400,{error:"invalid claim request"}); const p=JSON.parse(input.policyJson); validateHistoricalSources(p,input.sourceUrls); if(!Array.isArray(p.allowed_sources)||JSON.stringify(p.allowed_sources)!==JSON.stringify(input.sourceUrls)) throw new Error("policy allowed_sources must equal canonical historical URLs"); const expected={policyId:String(p.policy_id),holder:String(p.holder),latitudeE6:String(p.latitude_e6),longitudeE6:String(p.longitude_e6),policyVersion:Number(p.version),coverage:String(p.coverage),requestId:typeof input.requestId==="string"?input.requestId:input.claimId}; const result=await workflow.submit(input.claimId,[input.claimId,input.policyJson,input.claimJson,input.sourceUrls,input.expiry],expected); return json(res,202,{workflow:result}); } catch(error) { return json(res,400,{error:String(error)}); } }
  return json(res, 404, {error:"not found"});
});
const port = Number(process.env.PORT || process.env.API_PORT || 3001);
server.listen(port, "0.0.0.0", () => console.log(`Insurance Evaluator API on :${port}`));
