{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set work = cr.scratch_qf ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% set probq = cr.full ~ '.H' %}
{% macro lut(table, row_setup=false) %}
    SUB LR6 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR6 ; INC LR6 1 {% if row_setup and loop.last %}; SET LR4 LR2 ; SET LR1 CR1{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro imm(reg,val) %}
    SET {{ reg }} CR0 ;;
    INC {{ reg }} {{ val }} ;;
{% endmacro %}
{% macro clear() %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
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
{{ coefficient(2,1,8) }}
{{ coefficient(10,1,10) }}
    # Standalone guards use K-1; fused branches see the pre-INC index.
    SET LR8 {{ cr.K_pair }}.L ; SET LR7 {{ cr.K_pair }}.L ;;
    DEC LR8 1 ; DEC LR7 2 ;;

{% macro scan(label,source,dest) %}
    SET LR4 LR2 ; SET LR3 CR0 ; {{ dest }} {% if label == 'exp' %}LR4 {{ source }}{% else %}LR3 {{ source }} LR12{% endif %} ;;
{% if n > 128 %}
    BEQ LR8 CR0 {{ label }}_tail ;;
{{ label }}_full:
{{ caller(full, false) }}
{{ label }}_tail:
{% endif %}
{{ caller(tail, true) }}
{% endmacro %}
{% macro maximum(ds,first) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR0 {{ ds }}{% if ds == full %} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }}{% if not first %} ; INC LR3 1 ; BLT.S LR3 LR7 max_full{% endif %}{% endif %} ;;
{% endmacro %}

row:
{{ lut(cr.lut_exp2, true) }}
{{ imm('LR6',5) }}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR6 3 {% if n > 128 %}; BEQ LR8 CR0 max_single{% endif %} ;;
{% if n > 128 %}
{{ maximum(full,true) }}
    SET LR3 CR1 ;;
    BEQ LR3 LR8 max_tail ;;
max_full:
{{ maximum(full,false) }}
max_tail:
{{ maximum(tail,false) }}
    B max_ready ;;
max_single:
{% endif %}
{{ maximum(tail,true) }}
max_ready:
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;

{% call(ds,last) scan('exp',cr.in0,'LD.MULT R0') %}
{% for coeff in ['LR0','LR13'] %}
    MULT.RC.VV {{ coeff }} R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
    MULT.RC.VV {{ coeff }} R1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB{% if loop.last %} ; LD.MULT R0 LR6 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 ; ADD LR5 LR3 {{ cr.K_pair }}.L ;;
{% for phase in range(3) %}
{% set offset = 'LR14' if phase == 1 else 'LR5' %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} {{ offset }}{% if not loop.last %} ; ADD {{ 'LR5' if phase == 1 else 'LR14' }} {{ offset }} {{ cr.K_pair }}.L{% elif not last %} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR3 1 ; BLT.S LR3 LR7 exp_full{% endif %} ;;
{% endfor %}
{% endcall %}

{# Average root quantization error by sampling scales across one octave. #}
{% macro weights(ds,reduce=false,last=false) %}
{% for phase in range(4) %}
    MULT.RC.VS LR12 0 LR0 {{ ds }} {{ root }} ; {% if reduce %}AGG.SUM LR0 {{ ds }}{% else %}ACC.ADD{% if loop.first %}.FIRST{% endif %}{% endif %}{% if not loop.last %} ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR12 ; ADD LR5 {{ 'LR3' if loop.first else 'LR5' }} {{ cr.K_pair }}.L{% elif not reduce %} ; SET LR5 LR3{% elif last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR0{% else %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR12 ; BLT.S LR3 LR7 sum_full{% endif %} ;;
{% endfor %}
{% endmacro %}
{{ clear() }}
{% call(ds,last) scan('sum',cr.roots,'LD.MULT.CYCLIC') %}
{{ weights(ds,true,last) }}
{% endcall %}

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

{% call(ds,last) scan('normalize',cr.roots,'LD.MULT.CYCLIC') %}
{{ weights(ds) }}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR5 ; INC LR5 11 ;;
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR5 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; LD.MULT R1 LR5 {{ cr.tmp }} ;;
    MULT.RC.VV LR10 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ; SET LR5 LR4 ;;
    MULT.RC.VV LR11 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ work }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ probq }} {{ cr.probs }} LR5 ; INC LR4 1{% if not last %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR12 ; BLT.S LR3 LR7 normalize_full{% endif %} ;;
{% endcall %}
    ADD LR2 LR2 {{ cr.K_pair }}.L ;;
    BLT.S LR2 {{ cr.M }} row ;;

{# Transpose each column in one pass over the unsigned E4M4 scratch rows.
   EE broadcasts the source lane; RESHAPE writes only the destination lane. #}
{% macro scatter() %}MULT.EE LR10 CR1 0 LR0 {{ full }} {{ probq }} ; ACC.RESHAPE LRD12 LRD12 7{% endmacro %}
{% macro gather(label) %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR5 LR6 ;;
    LD.MULT R0 LR4 {{ cr.probs }} ; DEC LR5 1 ; BEQ LR5 CR1 {{ label }}_last ;;
    LD.MULT R0 LR4 {{ cr.probs }} ; {{ scatter() }} ; ADD LR4 LR4 {{ cr.K_pair }}.L ; DEC LR5 1 ; BEQ LR5 CR1 {{ label }}_advance ;;
{{ label }}_next:
    LD.MULT R0 LR4 {{ cr.probs }} ; {{ scatter() }} ; ADD LR4 LR4 {{ cr.K_pair }}.L ; DEC LR5 1 ; ADDBI LRD12 1 ; BNE LR5 CR1 {{ label }}_next ;;
{{ label }}_advance:
    ADDBI LRD12 1 ;;
{{ label }}_last:
    {{ scatter() }} ; ADD LR4 LR4 {{ cr.K_pair }}.L ;;
{% endmacro %}
{% macro emit(label,ds) %}
{{ gather(label) }}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ probq }} ; ACC.SUB ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ probq }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR1 {{ cr.M }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ probq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ probq }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
transpose_batch:
    SET LR10 CR0 ; SET LR9 CR0 ; SET LR7 CR0 ;;
transpose_column:
    ADD LR4 LR2 LR7 ; SET LR8 {{ cr.K_pair }}.H ; SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLE.S LR8 LR6 transpose_tail ;;
transpose_tile:
{{ emit('full_gather',full) }}
    DEC LR8 128 ;;
    BLT.S LR6 LR8 transpose_tile ;;
transpose_tail:
    SET LR6 LR8 ;;
{{ emit('tail_gather',cr.tail ~ '.H') }}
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
