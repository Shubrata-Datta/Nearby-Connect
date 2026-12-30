import {serviceApi} from '../_shared/service-api.mjs';
import {stagingConfig} from '../_shared/deployment.mjs';
import {workerHandler} from '../_shared/worker-handler.mjs';

const config=stagingConfig({...Deno.env.toObject(),NEARBY_ENV:'staging'});
Deno.serve(workerHandler(serviceApi(config),Deno.env.get('NEARBY_WORKER_TOKEN')));
