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

{# Scatter each packed output row from the two high-precision pieces. #}
{% set opack = [1, 128 // out0_d1] | max %}
{% set ochunks = (out0_d1 + 127) // 128 %}
{% macro pattern(lo,hi,step) %}
SET {{lo}} CR0 ; SET {{hi}} CR0 ;;
INC {{lo}} {{3*step}} ; INC {{hi}} {{7*step}} ;;
{% for i in range(2,-1,-1) %}
{% for bit in range(8) %}ADD {{lo}} {{lo}} {{lo}} ; ADD {{hi}} {{hi}} {{hi}} ;;{% endfor %}
{% if i %}INC {{lo}} {{i*step}} ; {% endif %}INC {{hi}} {{(i+4)*step}} ;;
{% endfor %}
{% endmacro %}
{% macro scatter(piece, chunk) %}
SET LR12 LR6 ;;
{{ pattern('LR2','LR3',1) }}
{{ at('LR9',opack) }}
{% if chunk %}{{ bump('LR12', (chunk * 512 // width) * 2 * channels) }}{% endif %}
{% if piece %}INC LR12 1 ;;{% endif %}
scatter_slot_{{piece}}_{{chunk}}:
SET LR7 LR12 ; SET LR5 LR14 ;;
{{ pattern('LR0','LR1',4) }}
ADDB LRD0 LR14 ;;
{{ at('LR8',([128,out0_d1] | min) // 8) }}
scatter_token_{{piece}}_{{chunk}}:
LD.MULT R0 LR7 {{cr.tmp}} ;;
MULT.VE LR4 CR1 0 LR4 {{ds}} {{w}} ; ACC.RESHAPE LRD0 LRD2 0 ;;
ADDBI LRD2 8 ; ADDBI LRD0 32 ; INC LR5 32 ;;
DEC LR8 1 ;;
{% if width < 512 %}
BLT.S LR5 LR13 scatter_no_wrap_{{piece}}_{{chunk}} ;;
SUB LR5 LR5 LR13 ; ADDBI LRD0 {{ 0 - width }} ;;
{{ bump('LR7',2*channels) }}
scatter_no_wrap_{{piece}}_{{chunk}}:
{% endif %}
BNE LR8 CR0 scatter_token_{{piece}}_{{chunk}} ;;
INC LR12 2 ; DEC LR9 1 ;;
BNE LR9 CR0 scatter_slot_{{piece}}_{{chunk}} ;;
{% endmacro %}
SET LR11 CR0 ; SET LR14 CR0 ; SET LR4 CR0 ;;
SET LR0 CR0 ; SET LR1 CR0 ;;
output_phase:
{{ at('LR6',16) }}
{{ at('LR13',width) }}
{{ at('LR15',channels) }}
output_groups:
{% for chunk in range(ochunks) %}
{{ scatter(0,chunk) }}
{{ at('LR8',8) }}
ACTIVATE.QUANTIZE identity {{ds}} {{w}} {{cr.tmp}} LR8 ;;
{{ scatter(1,chunk) }}
{{ at('LR8',8) }}
LD.MULT R0 LR8 {{cr.tmp}} ;;
MULT.VE LR4 CR1 0 LR4 {{ds}} {{w}} ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR11 ;;
INC LR11 1 ;;
{% endfor %}
{{ bump('LR6',2*opack) }}
DEC LR15 {{opack}} ;;
BLT.S CR0 LR15 output_groups ;;
{{ at('LR13',out0_d0) }}
INC LR14 1 ;;
BLT.S LR14 LR13 output_phase ;;
HALT ;;
