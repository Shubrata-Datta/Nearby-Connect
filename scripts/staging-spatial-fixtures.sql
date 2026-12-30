-- Read-only synthetic geodesic construction. No actual user locations queried.
select jsonb_agg(jsonb_build_object('metres',metres,'latitude',extensions.st_y(point::extensions.geometry),'longitude',extensions.st_x(point::extensions.geometry),'measured',extensions.st_distance(origin,point))) as samples
from (select metres,origin,extensions.st_project(origin,case when metres=500 then 500-0.00000001 else metres end,0) as point
from (select metres,extensions.st_setsrid(extensions.st_makepoint(0,0),4326)::extensions.geography as origin from unnest(array[499,500,501]) metres) x) y;
