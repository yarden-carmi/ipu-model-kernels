{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set work = cr.scratch_qf ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% set probq = cr.full ~ '.H' %}
{% macro lut(table) %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR6 ; {% if i == 0 %}SET LR6 CR0{% else %}INC LR6 1{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro imm(reg,val) %}
    SET {{ reg }} CR0 ;;
    INC {{ reg }} {{ val }} ;;
{% endmacro %}
{% macro clear(extra='') %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST {{ extra }} ;;
{% endmacro %}
{# Generate the dyadic coefficients for log2(e)/2 and a root scale. #}
{% macro coefficient(power,count,slot) %}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',power) }}
power_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; DEC LR6 1 ;;
    BNE LR6 CR0 power_{{ slot }} ;;
{{ imm('LR1',slot) }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',count) }}
count_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR6 1 ;;
    BNE LR6 CR0 count_{{ slot }} ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ;;
{{ lut(cr.lut_exp2) }}
{{ imm('LR10',128) }}
    ADD LR11 LR10 LR10 ;;
    ADD LR13 LR11 LR10 ; SET LR12 CR0 ;;
{{ imm('LR9',7) }}
{{ clear() }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR9 ;;
{{ coefficient(5,23,5) }}
{{ coefficient(13,21,6) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR13 ;;
{{ coefficient(1,1,8) }}
{{ coefficient(10,1,10) }}
    SET LR8 {{ cr.K }} ;;
    DEC LR8 1 ;;
    SUB LR7 LR8 CR1 ;;
{{ imm('LR14',5) }}
{# Dispatch once: two chunks can run straight through, with the second
   input load issued alongside arithmetic on the first. #}
    BEQ LR8 CR1 row_pair ;;

{% macro scan(label,pair,init='') %}
{% if pair %}
    {{ init }} ;;
{{ caller(full, false) }}
{{ caller(tail, true) }}
{% else %}
    SET LR4 LR2 ; SET LR3 CR0 ;;
    BEQ LR8 CR0 {{ label }}_tail ;;
{{ label }}_full:
{{ caller(full, false) }}
{{ label }}_tail:
{{ caller(tail, true) }}
{% endif %}
{% endmacro %}
{% macro next_chunk(label,last,pair) %}{% if not last %} ; INC LR3 1{% if not pair %} ; BLT.S LR3 LR7 {{ label }}_full{% endif %}{% endif %}{% endmacro %}
{% macro maximum(ds,first) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR0 {{ ds }} ; INC LR4 1 ;;
{% endmacro %}

{% macro row_body(pair,label) %}
{{ label }}:
{{ lut(cr.lut_exp2) }}
{{ clear('; LD.MULT.CYCLIC LR14 ' ~ cr.tmp ~ ' LR0 ; SET LR4 LR2 ; SET LR1 CR1 ; SET LR6 LR14') }}
{% if pair %}
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR6 3 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
{% else %}
    INC LR6 3 ; BEQ LR8 CR0 max_single ;;
{{ maximum(full,true) }}
    SET LR3 CR1 ;;
    BEQ LR3 LR8 max_tail ;;
max_full:
{{ maximum(full,false) }}
    INC LR3 1 ;;
    BLT.S LR3 LR8 max_full ;;
max_tail:
{{ maximum(tail,false) }}
    B max_ready ;;
max_single:
{{ maximum(tail,true) }}
max_ready:
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% if pair %} ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %} ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;

{% call(ds,last) scan('exp',pair,'SET LR4 LR2 ; SET LR3 CR0') %}
{% if not pair %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% endif %}
{% for coeff in ['LR0','LR13'] %}
    MULT.RC.VV {{ coeff }} R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
    MULT.RC.VV {{ coeff }} R1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB{% if loop.last %} ; LD.MULT R0 LR6 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 ; ADD LR5 LR3 {{ cr.K }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR5{% if pair and not last %} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}{{ next_chunk('exp',last,pair) }} ;;
{% endcall %}

{# Average root quantization error by sampling scales across one octave. #}
{% macro weights(ds,reduce=false,last=false,pair=false) %}
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR12 ; ADD LR5 LR3 {{ cr.K }} ;;
{% for phase in range(2) %}
    MULT.RC.VS LR12 0 LR0 {{ ds }} {{ root }} ; {% if reduce %}AGG.SUM LR0 {{ ds }}{% else %}ACC.ADD{% if loop.first %}.FIRST{% endif %}{% endif %}{% if not loop.last %} ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR12{% elif reduce %}{% if last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR0{% else %}{{ next_chunk('sum',last,pair) }}{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% if pair %}
{{ clear('; SET LR3 CR0') }}
{{ weights(full,true,false,true) }}
{{ weights(tail,true,true,true) }}
{% else %}
{{ clear() }}
{% call(ds,last) scan('sum',false) %}
{{ weights(ds,true,last,false) }}
{% endcall %}
{% endif %}

{# Split the sum and refine the reciprocal using its rounding residual. #}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ work }} ; ACC.SUB ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ;;
{{ lut(cr.lut_reciprocal) }}
    MULT.EE LR10 CR1 0 LR0 {{ full }} {{ work }} ; ACC.ADD ; ACTIVATE.QUANTIZE reciprocal {{ full }} {{ work }} {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR10 ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR12 ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR6 CR0 ;;
    INC LR6 10 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR12 ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR10 LR0 0 LR0 {{ full }} {{ work }} ; ACC.SUB ;;
    MULT.RC.VE LR10 LR10 0 LR0 {{ full }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR12 ;;
    MULT.RC.VS LR12 0 LR0 {{ full }} {{ work }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ;;
{{ imm('LR6',11) }}

{% call(ds,last) scan('normalize',pair,'SET LR4 LR2 ; SET LR3 CR0') %}
{{ weights(ds) }}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR5 ; ADD LR5 LR3 LR6 ;;
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR5 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; LD.MULT R1 LR5 {{ cr.tmp }} ;;
    MULT.RC.VV LR10 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR11 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ work }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR5 ; SET LR5 LR4 ; INC LR4 1{{ next_chunk('normalize',last,pair) }} ;;
{% endcall %}
    ADD LR2 LR2 {{ cr.K }} ;;
    BLT.S LR2 {{ cr.M }} {{ label }} ;;
    HALT ;;
{% endmacro %}

{{ row_body(false,'row') }}
{{ row_body(true,'row_pair') }}

{# Transpose each column in one pass over the unsigned E4M4 scratch rows.
   EE broadcasts the source lane; RESHAPE writes only the destination lane. #}
{% macro scatter() %}MULT.EE LR10 CR1 0 LR0 {{ full }} {{ probq }} ; ACC.RESHAPE LRD12 LRD12 7{% endmacro %}
{% macro gather(label) %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR5 LR6 ;;
    LD.MULT R0 LR4 CR0 ; DEC LR5 1 ; BEQ LR5 CR1 {{ label }}_last ;;
    LD.MULT R0 LR4 CR0 ; {{ scatter() }} ; ADD LR4 LR4 {{ cr.K }} ; DEC LR5 1 ; BEQ LR5 CR1 {{ label }}_advance ;;
{{ label }}_next:
    LD.MULT R0 LR4 CR0 ; {{ scatter() }} ; ADD LR4 LR4 {{ cr.K }} ; DEC LR5 1 ; ADDBI LRD12 1 ; BNE LR5 CR1 {{ label }}_next ;;
{{ label }}_advance:
    ADDBI LRD12 1 ;;
{{ label }}_last:
    {{ scatter() }} ; ADD LR4 LR4 {{ cr.K }} ;;
{% endmacro %}
{% macro emit(label,ds) %}
{{ gather(label) }}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
    SET LR2 LR7 ; SET LR3 CR0 ; ADD LR1 LR7 {{ cr.M }} ;;
transpose_batch:
    SET LR10 CR0 ; SET LR9 CR0 ; SET LR7 CR0 ;;
transpose_column:
    ADD LR4 LR2 LR7 ; SET LR8 LR14 ; SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLE.S LR8 LR6 transpose_tail ;;
transpose_tile:
{{ emit('full_gather',full) }}
    DEC LR8 128 ;;
    BLT.S LR6 LR8 transpose_tile ;;
transpose_tail:
    SET LR6 LR8 ;;
{{ emit('tail_gather',cr.out_tail ~ '.L') }}
    INC LR9 1 ; INC LR10 1 ;;
    BEQ LR9 LR15 transpose_next_batch ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLT.S LR10 LR6 transpose_column ;;
    SET LR10 CR0 ; INC LR7 1 ; B transpose_column ;;
transpose_next_batch:
    SUB LR2 LR4 LR7 ;;
    BLT.S LR2 LR1 transpose_batch ;;
    HALT ;;
