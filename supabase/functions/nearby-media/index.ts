import {serviceApi} from '../_shared/service-api.mjs';
import {stagingConfig} from '../_shared/deployment.mjs';
import {mediaHandler} from '../_shared/media-handler.mjs';

const config=stagingConfig({...Deno.env.toObject(),NEARBY_ENV:'staging'});
Deno.serve(mediaHandler(serviceApi(config),{processorUrl:Deno.env.get('NEARBY_PROCESSOR_URL')}));
