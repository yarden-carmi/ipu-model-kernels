{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set w = cr.wide ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set pack = [in0_d2, [1, 128 // in0_d3] | max] | min %}
{% set tiles = (in0_d2 + pack - 1) // pack %}
{% set width = pack * in0_d3 %}
{% macro bump(r,n) %}
{% for i in range(0,n,255) %}INC {{r}} {{ [255,n-i] | min }} ;;{% endfor %}
{% endmacro %}
{% macro at(r,n) %}
SET {{r}} CR0 ;;
{{ bump(r,n) }}
{% endmacro %}
{% macro v(op='ADD', fmt=q, r='R0') %}
MULT.VE {{'LR9' if r == 'R1' else 'LR0'}} CR1 0 LR0 {{ds}} {{fmt}} ; ACC.{{op}}
{% endmacro %}
{% macro store(n,fmt=q,act='identity') %}
ACTIVATE.QUANTIZE {{act}} {{cr.tile_ds}}.L {{fmt}} {{cr.tmp}} {{n}}
{% endmacro %}
{% macro rc(s,op='ADD',r='R0',fmt=q) %}
MULT.RC.VV {{s}} {{r}} 0 LR0 {{ds}} {{fmt}} ; ACC.{{op}}
{% endmacro %}
{% macro scale() %}
{# Multiply the lane-wise channel reduction by a split reciprocal. #}
{{ store('LR0') }} ; LD.MULT.CYCLIC LR0 {{cr.gamma}} LR9 ; SET LR12 CR1 ;;
LD.MULT R0 LR0 {{cr.tmp}} ;;
{{ v('SUB') }} ; {{ store('LR12') }} ; LD.MULT.CYCLIC LR12 {{cr.gamma}} LR10 ;;
{{ rc('LR9','ADD.FIRST') }} ;;
{{ rc('LR10') }} ; LD.MULT R0 LR12 {{cr.tmp}} ;;
{{ rc('LR9') }} ;;
{% endmacro %}
SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
{{ bump('LR6',16) }}
{{ at('LR3',channels) }}
{{ at('LR9',128) }}
{{ at('LR10',256) }}
{{ at('LR11',384) }}
{% for i in range(5) %}LD.LUT {{i}} {{cr.lut_rsqrt}} LR0{% if i %} ; INC LR0 1{% endif %} ;;{% endfor %}
SET LR0 CR0 ;;
{{ at('LR12',6) }}
SET LR13 CR1 ; LD.MULT R0 LR13 {{cr.epsilon}} ;;
{{ v('ADD.FIRST') }} ; {{ store('LR12',w) }} ;;
tile:
{# Each lane is one patch. Reduce across channel rows without moving lanes. #}
{{ at('LR12',3) }}
LD.MULT R1 LR12 {{cr.epsilon}} ;;
SET LR4 LR2 ; SET LR5 LR3 ; LD.MULT.CYCLIC LR4 {{cr.in0}} LR9 ;;
MULT.VE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
sum_channels:
MULT.RC.VV LR9 R1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; ADD LR4 LR4 {{cr.tiles}} ; DEC LR5 1 ; BEQ LR5 CR1 sum_done ;;
LD.MULT.CYCLIC LR4 {{cr.in0}} LR9 ; B sum_channels ;;
sum_done:
{{ scale() }}
{{ at('LR12',2) }}
{{ store('LR12',iq) }} ;;
LD.MULT R0 LR12 {{cr.tmp}} ;;
{{ v('SUB',iq) }} ; INC LR12 1 ; {{ store('LR12',iq) }} ;;
LD.MULT R0 LR12 {{cr.tmp}} ;;
{{ v('SUB',iq) }} ; INC LR12 1 ; {{ store('LR12',iq) }} ;;

{# Center in input format, then square both pieces in affine format. #}
{{ at('LR12',2) }}
LD.MULT R1 LR12 {{cr.tmp}} ;;
INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR11 ;;
INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR9 ;;
{{ at('LR12',3) }}
LD.MULT.CYCLIC LR12 {{cr.epsilon}} LR10 ;;
SET LR4 LR2 ; SET LR5 LR3 ;;
{{ at('LR12',4) }}
SET LR7 LR6 ;;
center_channels:
LD.MULT R0 LR4 {{cr.in0}} ;;
MULT.RC.VV LR10 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
{{ v('SUB',iq,'R1') }} ;;
MULT.RC.VE LR11 CR1 0 LR0 {{ds}} {{iq}} ; ACC.SUB ; {{ store('LR7') }} ;;
MULT.RC.VE LR9 CR1 0 LR0 {{ds}} {{iq}} ; ACC.SUB ; {{ store('LR7') }} ;;
LD.MULT R0 LR7 {{cr.tmp}} ;;
{{ v('SUB') }} ; INC LR7 1 ; {{ store('LR7') }} ;;
INC LR7 1 ; ADD LR4 LR4 {{cr.tiles}} ; DEC LR5 1 ; BNE LR5 CR1 center_channels ;;
MULT.VE LR0 CR0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; SET LR7 LR6 ; SET LR5 LR3 ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR9 ;;
variance_channels:
MULT.RC.VS LR9 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR7 1 ; LD.MULT R0 LR7 {{cr.tmp}} ;;
{{ rc('LR9') }} ; LD.MULT.CYCLIC LR7 {{cr.tmp}} LR10 ;;
{{ rc('LR9') }} ;;
{{ rc('LR10') }} ; INC LR7 1 ; DEC LR5 1 ; BEQ LR5 CR1 variance_done ;;
LD.MULT.CYCLIC LR7 {{cr.tmp}} LR9 ; B variance_channels ;;
variance_done:
{{ scale() }}
LD.MULT R0 LR0 {{cr.epsilon}} ;;
{{ v() }} ; {{ store('LR12',w,'rsqrt') }} ;;
{# Refine the LUT seed by half of its relative squared error. #}
{{ store('LR0',w) }} ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR9 ;;
LD.MULT R0 LR0 {{cr.tmp}} ;;
{{ v('SUB',w) }} ; SET LR13 CR0 ;;
INC LR13 4 ; {{ store('LR13',w) }} ;;
{% macro refine(first) %}
{% if not first %}
INC LR13 1 ; LD.MULT R0 LR13 {{cr.tmp}} ;;
MULT.RC.VS LR9 0 LR0 {{ds}} {{w}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR13 {{cr.tmp}} LR11 ;;
{{ rc('LR9',fmt=w) }} ; DEC LR13 1 ;;
{{ rc('LR9',fmt=w) }} ;;
{{ rc('LR11',fmt=w) }} ; INC LR12 1 ; {{ store('LR12',w) }} ;;
{% else %}
MULT.RC.VS LR9 0 LR0 {{ds}} {{w}} ; ACC.ADD.FIRST ; INC LR12 1 ; {{ store('LR12',w) }} ;;
{% endif %}
LD.MULT R0 LR12 {{cr.tmp}} ;;
{{ v('SUB',w) }} ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR10 ;;
INC LR12 1 ; {{ store('LR12',w) }} ;;
LD.MULT.CYCLIC LR12 {{cr.tmp}} LR11 ;;
LD.MULT R0 LR0 {{cr.tmp}} ;;
{{ rc('LR10','SUB.FIRST',fmt=w) }} ;;
{{ rc('LR11','SUB',fmt=w) }} ; DEC LR12 2 ; LD.MULT R0 LR13 {{cr.tmp}} ;;
{{ rc('LR10','SUB',fmt=w) }} ;;
{{ rc('LR11','SUB',fmt=w) }} ; INC LR12 1 ; LD.MULT R0 LR12 {{cr.epsilon}} ;;
DEC LR12 1 ;;
{{ v() }} ; {{ store('LR12',w) }} ;;
LD.MULT R0 LR12 {{cr.tmp}} ;;
{{ rc('LR9','ADD.FIRST',fmt=w) }} ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{cr.tmp}} LR11 ;;
{% if not first %}{{ rc('LR11',fmt=w) }} ;;
{% endif %}
{{ store('LR12',w) }} ; INC LR13 1 ; LD.MULT R1 LR13 {{cr.tmp}} ;;
{# Use the scalar half in R1 to halve the correction. #}
LD.MULT.CYCLIC LR12 {{cr.tmp}} LR10 ;;
MULT.RC.VE LR10 LR9 0 LR0 {{ds}} {{w}} ; ACC.ADD.FIRST ;;
MULT.RC.VE LR9 CR1 0 LR0 {{ds}} {{w}} ; ACC.ADD ;;
{% if not first %}MULT.RC.VE LR11 CR1 0 LR0 {{ds}} {{w}} ; ACC.ADD ;;
{% endif %}
{% endmacro %}
{% for iteration in range(3) %}
{% if not loop.first %}
{{ store('LR12',w) }} ;;
LD.MULT R0 LR12 {{cr.tmp}} ;;
{{ v('SUB',w) }} ; DEC LR13 1 ; {{ store('LR13',w) }} ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR9 ;;
DEC LR13 1 ;;
{% endif %}
{{ refine(loop.first) }}
{% endfor %}
{{ store('LR12') }} ;;
LD.MULT R0 LR12 {{cr.tmp}} ;;
{{ v('SUB') }} ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR9 ;;
INC LR12 1 ; {{ store('LR12') }} ;;
LD.MULT.CYCLIC LR12 {{cr.tmp}} LR10 ;;

SET LR5 LR3 ; SET LR7 CR1 ; SET LR8 CR0 ;;
INC LR7 1 ;;
affine_channels:
LD.MULT R0 LR6 {{cr.tmp}} ;;
{{ rc('LR9','ADD.FIRST') }} ;;
{{ rc('LR10') }} ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.tmp}} ;;
{{ rc('LR9') }} ;;
{{ rc('LR10') }} ; {{ store('LR12') }} ; LD.MULT R1 LR7 {{cr.gamma}} ;;
LD.MULT R0 LR12 {{cr.tmp}} ;;
{{ v('SUB') }} ; INC LR12 1 ; {{ store('LR12') }} ;;
LD.MULT.CYCLIC LR12 {{cr.tmp}} LR11 ;;
{{ rc('LR11','ADD.FIRST','R1') }} ; DEC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR11 ;;
{{ rc('LR11','ADD','R1') }} ; INC LR7 1 ; LD.MULT R1 LR7 {{cr.gamma}} ;;
{{ rc('LR11','ADD','R1') }} ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR11 ;;
{{ rc('LR11','ADD','R1') }} ; LD.MULT R0 LR8 {{cr.beta}} ;;
{{ v() }} ; INC LR8 1 ; LD.MULT R0 LR8 {{cr.beta}} ;;
{{ v() }} ; DEC LR6 1 ; {{ store('LR6',w) }} ;;
LD.MULT R0 LR6 {{cr.tmp}} ;;
{{ v('SUB',w) }} ; INC LR6 1 ; INC LR7 1 ; INC LR8 1 ; {{ store('LR6',w) }} ;;
INC LR6 1 ; DEC LR12 1 ; DEC LR5 1 ; BNE LR5 CR1 affine_channels ;;
INC LR2 1 ;;
BLT.S LR2 {{cr.tiles}} tile ;;

{# Transpose four phases per channel into packed output rows. #}
{% macro output_group(n, label, tail=false) %}
SET LR4 LR6 ; SET LR2 LR14 ; SET LR3 LR14 ;;
{% for i in range(n) %}
LD.MULT R0 LR4 {{cr.tmp}} {% if i %}; ADDBI LRD2 4 {% endif %};;
MULT.VE LR12 CR1 0 LR12 {{ds}} {{w}} ; ACC.RESHAPE LRD0 LRD2 4 ; INC LR4 2 ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{cr.full}}.L {{w}} {{cr.tmp}} LR12 ;;
LD.MULT R0 LR12 {{cr.tmp}} ; SET LR13 CR1 ;;
MULT.VE LR12 CR1 0 LR12 {{ds}} {{w}} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{w}} {{cr.tmp}} LR13 ;;
SET LR4 LR6 ; SET LR2 LR14 ; SET LR3 LR14 ;;
INC LR4 1 ;;
{% for i in range(n) %}
LD.MULT R0 LR4 {{cr.tmp}} {% if i %}; ADDBI LRD2 4 {% endif %};;
MULT.VE LR12 CR1 0 LR12 {{ds}} {{w}} ; ACC.RESHAPE LRD0 LRD2 4 ; INC LR4 2 ;;
{% endfor %}
LD.MULT R0 LR12 {{cr.tmp}} ;;
MULT.VE LR12 CR1 0 LR12 {{ds}} {{w}} ; ACC.ADD ; LD.MULT R0 LR13 {{cr.tmp}} ;;
MULT.VE LR12 CR1 0 LR12 {{ds}} {{w}} ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.{{'H' if tail else 'L'}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
INC LR5 1 ;;
{{ bump('LR6',2*n) }}
{% endmacro %}
SET LR5 CR0 ; SET LR12 CR0 ;;
{{ at('LR9',16) }}
{{ at('LR11',tiles) }}
output_tile:
SET LR0 LR14 ; SET LR1 LR14 ;;
{{ at('LR7',width // 4) }}
output_token:
SET LR6 LR9 ;;
{% if channels // 32 %}
{{ at('LR10',channels // 32) }}
output_groups:
{{ output_group(32,'full_group') }}
DEC LR10 1 ; BNE LR10 CR1 output_groups ;;
{% endif %}
{% if channels % 32 %}
{{ output_group(channels % 32,'tail_group',true) }}
{% endif %}
ADDBI LRD0 4 ; DEC LR7 1 ; BNE LR7 CR1 output_token ;;
{{ bump('LR9',2*channels) }}
DEC LR11 1 ; BNE LR11 CR1 output_tile ;;
HALT ;;
