{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set work = cr.scratch_qf ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set scalar = full %}
{% set highq = cr.scratch_qf ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro lut(table) %}
    SUB LR6 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR6 ; INC LR6 1 ;;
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

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 LR14 ;;
{# Reconstruct each packed logical row in aligned scratch. #}
stage_row:
    SET LR4 {{ cr.K }} ;;
stage_chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR12 LR1 CR1 ;;
    BLT.S LR12 LR15 stage_second ;;
    SET LR12 LR1 ;;
stage_second:
    SET LR7 CR0 ;;
    INC LR7 128 ;;
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR7 ;;
    SET LR7 LR2 ;;
    INC.MODP2 LR7 CR0 4 ;;
    SUB LR6 LR2 LR7 ;;
    BEQ LR7 CR0 stage_direct ;;
    SET LR8 {{ cr.out_tail }} ; SET LR9 {{ cr.out_tail }} ;;
    ADDBI LRD8 4 ;;
    SET LR8 {{ cr.out_tail }} ;;
    SET LR10 LR8 ; SET LR11 LR9 ;;
    ADDB LRD8 LR7 ;;
{% for i in range(14) %}
    MULT.RC.VE LR6 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD8 LRD10 0 {% if not loop.first %}; ADDBI LRD8 8 ; ADDBI LRD10 8{% endif %} ;;
{% endfor %}
    INC LR6 112 ; SET LR8 {{ cr.out_tail }} ; SET LR9 {{ cr.out_tail }} ;;
    ADDBI LRD8 4 ;;
    SET LR8 {{ cr.out_tail }} ;;
    ADDB LRD8 LR7 ;;
    ADDBI LRD10 8 ; MULT.RC.VE LR6 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD8 LRD10 0 ;;
    ADDBI LRD8 8 ; ADDBI LRD10 8 ; MULT.RC.VE LR6 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD8 LRD10 0 ;;
    B stage_store ;;
stage_direct:
    MULT.RC.VE LR2 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
stage_store:
    ADD LR5 LR3 {{ cr.full }}.H ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} CR0 LR5 ;;
    LD.MULT R0 LR5 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ADD LR5 LR5 {{ cr.M }} ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} CR0 LR5 ; INC LR3 1 ; DEC LR4 1 ;;
    BEQ LR4 CR0 stage_row_end ;;
    INC LR1 1 ; B stage_chunk ;;
stage_row_end:
    SET LR5 {{ cr.K }} ;;
    DEC LR5 1 ;;
    SET LR6 {{ cr.tail }}.H ;;
    ADD LR2 LR2 LR6 ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLT.S LR2 LR6 stage_no_carry ;;
    DEC LR2 128 ; INC LR1 1 ;;
stage_no_carry:
    DEC LR13 1 ;;
    BNE LR13 CR0 stage_group_done ;;
    SET LR13 LR14 ; BEQ LR2 CR0 stage_group_done ;;
    INC LR1 1 ; SET LR2 CR0 ;;
stage_group_done:
    BLT.S LR3 {{ cr.M }} stage_row ;;
    SET LR2 CR0 ;;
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
{{ coefficient(3,1,8) }}
{{ coefficient(10,1,10) }}
    SET LR8 {{ cr.K }} ;;
    DEC LR8 1 ;;
    SUB LR7 LR8 CR1 ;;

{% macro scan(label,setup='') %}
    SET LR4 LR2 ; SET LR3 CR0 ;;
{% if label == 'exp' %}    ADD LR4 LR4 {{ cr.full }}.H ;;{% endif %}
    BEQ LR8 CR0 {{ label }}_tail {{ setup }} ;;
{{ label }}_full:
{{ caller(full, false) }}
{{ label }}_tail:
{{ caller(tail, true) }}
{% endmacro %}
{% macro next_chunk(label,last) %}{% if not last %} ; INC LR3 1 ; BLT.S LR3 LR7 {{ label }}_full{% endif %}{% endmacro %}
{% macro maximum(ds,first,extra) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR0 {{ ds }} {{ extra }} ;;
{% endmacro %}
{% set max_store = '; ACTIVATE.QUANTIZE identity ' ~ scalar ~ ' ' ~ q ~ ' ' ~ cr.tmp ~ ' LR1' %}

row:
{{ lut(cr.lut_exp2) }}
    INC LR6 1 ; SET LR4 LR2 ; SET LR1 CR1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    ADD LR4 LR4 {{ cr.full }}.H ;;
    LD.MULT R0 LR4 CR0 ; BEQ LR8 CR0 max_single ;;
{# Each full chunk has a successor (either full or tail). #}
{{ maximum(full,true,'; INC LR4 1 ; SET LR3 CR1 ; LD.MULT R0 LR4 CR0 ; BEQ LR7 CR0 max_tail') }}
max_full:
{{ maximum(full,false,'; INC LR4 1 ; INC LR3 1 ; LD.MULT R0 LR4 CR0 ; BLT.S LR3 LR7 max_full') }}
max_tail:
{{ maximum(tail,false,max_store ~ ' ; B max_ready') }}
max_single:
{{ maximum(tail,true,max_store) }}
max_ready:
    LD.MULT R1 LR1 {{ cr.tmp }} ;;

{% call(ds,last) scan('exp') %}
    ADD LR5 LR4 {{ cr.M }} ;;
    LD.MULT R0 LR5 CR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR4 CR0 ;;
{% for coeff in ['LR0','LR13'] %}
    MULT.RC.VV {{ coeff }} R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE {{ coeff }} LR10 0 LR0 {{ ds }} {{ q }} ; ACC.SUB{% if loop.last %} ; SET LR6 CR0{% endif %} ;;
{% if loop.last %}    INC LR6 8 ; LD.MULT R0 LR6 {{ cr.tmp }} ;;{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 ; ADD LR5 LR3 {{ cr.K }} ; INC LR4 1 ;;
{% for phase in range(7) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR5{% if loop.last %}{% if not last %} ; LD.MULT R0 LR4 CR0{% endif %}{{ next_chunk('exp',last) }}{% endif %} ;;
{% if not loop.last %}    ADD LR5 LR5 {{ cr.K }} ;;{% endif %}
{% endfor %}
{% endcall %}

{# Average root quantization error by sampling scales across one octave. #}
{% macro weights(ds,reduce=false,last=false) %}
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR12 ; ADD LR5 LR3 {{ cr.K }} ;;
{% for phase in range(8) %}
    MULT.RC.VS LR12 0 LR0 {{ ds }} {{ root }} ; {% if reduce %}AGG.SUM LR0 {{ ds }}{% else %}ACC.ADD{% if loop.first %}.FIRST{% endif %}{% endif %}{% if not loop.last %} ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR12{% elif reduce %}{% if last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR0{% else %}{{ next_chunk('sum',last) }}{% endif %}{% else %} ; SET LR6 CR0{% endif %} ;;
{% if not loop.last %}    ADD LR5 LR5 {{ cr.K }} ;;{% endif %}
{% endfor %}
{% endmacro %}
{% call(ds,last) scan('sum','; MULT.VE LR0 CR0 0 LR0 ' ~ full ~ ' ' ~ q ~ ' ; ACC.ADD.FIRST') %}
{{ weights(ds,true,last) }}
{% endcall %}

{# Split the sum and refine the reciprocal using its rounding residual. #}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ work }} ; ACC.SUB ; INC LR1 1 ; SET LR6 CR0 ; LD.LUT 0 {{ cr.lut_reciprocal }} LR6 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ; INC LR6 1 ; LD.LUT 1 {{ cr.lut_reciprocal }} LR6 ;;
{% for i in range(2,5) %}
    INC LR6 1 ; LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR6 ;;
{% endfor %}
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

{% call(ds,last) scan('normalize') %}
{{ weights(ds) }}
    INC LR6 11 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR5 ; ADD LR5 LR3 LR6 ;;
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR5 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; LD.MULT R1 LR5 {{ cr.tmp }} ;;
    MULT.RC.VV LR10 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR11 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ work }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ 'relu' if act == 'identity' else act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR4 ;;
    INC LR4 1{{ next_chunk('normalize',last) }} ;;
{% endcall %}
    ADD LR2 LR2 {{ cr.K }} ;;
    BLT.S LR2 {{ cr.M }} row ;;
    HALT ;;
{% if false %}
{{ lut(cr.lut_exp2) }}
{{ coefficient(120,1,12) }}
{% macro scatter(fmt) %}MULT.EE LR10 CR1 0 LR0 {{ full }} {{ fmt }} ; ACC.RESHAPE LRD12 LRD12 7{% endmacro %}
{% macro gather(label,fmt) %}
{% if label.startswith('gather_32') %}
    SET LR12 CR0 ; SET LR13 CR0 ; LD.MULT R0 LR4 CR0 ;;
    LD.MULT R0 LR4 CR0 ; {{ scatter(fmt) }} ; ADD LR4 LR4 {{ cr.K }} ;;
{% for i in range(30) %}
    LD.MULT R0 LR4 CR0 ; {{ scatter(fmt) }} ; ADD LR4 LR4 {{ cr.K }} ; ADDBI LRD12 1 ;;
{% endfor %}
    ADDBI LRD12 1 ;;
    {{ scatter(fmt) }} ; ADD LR4 LR4 {{ cr.K }} ;;
{% else %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR5 LR6 ; LD.MULT R0 LR4 CR0 ;;
    DEC LR5 1 ; BEQ LR5 CR1 {{ label }}_last ;;
    LD.MULT R0 LR4 CR0 ; {{ scatter(fmt) }} ; ADD LR4 LR4 {{ cr.K }} ; DEC LR5 1 ; BEQ LR5 CR1 {{ label }}_advance ;;
{{ label }}_next:
    LD.MULT R0 LR4 CR0 ; {{ scatter(fmt) }} ; ADD LR4 LR4 {{ cr.K }} ; DEC LR5 1 ; ADDBI LRD12 1 ; BNE LR5 CR1 {{ label }}_next ;;
{{ label }}_advance:
    ADDBI LRD12 1 ;;
{{ label }}_last:
    {{ scatter(fmt) }} ; ADD LR4 LR4 {{ cr.K }} ;;
{% endif %}
{% endmacro %}
{% macro emit(label,ds) %}
    SET LR11 LR4 ; ADD LR4 LR4 {{ cr.M }} ;;
{{ gather(label ~ '_lo',probq) }}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ probq }} {{ cr.tmp }} LR0 ; SET LR4 LR11 ;;
{{ gather(label ~ '_hi',highq) }}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ probq }} ; ACC.ADD ; SET LR5 CR0 ; SET LR12 CR0 ;;
    INC LR5 12 ; LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR12 ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act == 'identity' else act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
{% if label != 'gather_32' %}    INC LR3 1 ;;{% endif %}
{% endmacro %}
    SET LR7 {{ cr.full }}.H ;;
    SET LR2 LR7 ; SET LR3 CR0 ; ADD LR1 LR7 {{ cr.M }} ;;
transpose_batch:
    SET LR10 CR0 ; SET LR9 CR0 ; SET LR7 CR0 ;;
    SET LR6 CR0 ;;
    INC LR6 32 ;;
    BEQ LR14 LR6 transpose_32 ;;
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
    SET LR6 {{ cr.tail }}.H ;;
    ADD LR3 LR3 LR6 ;;
    SET LR8 LR14 ;;
subtract_tiles:
    DEC LR3 1 ; DEC LR8 128 ;;
    BLT.S CR0 LR8 subtract_tiles ;;
    INC LR9 1 ; INC LR10 1 ;;
    BEQ LR9 LR15 transpose_next_batch ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLT.S LR10 LR6 transpose_column ;;
    SET LR10 CR0 ; INC LR7 1 ; B transpose_column ;;
transpose_32:
    ADD LR4 LR2 LR7 ; SET LR6 LR14 ;;
{{ emit('gather_32',cr.out_tail ~ '.L') }}
    SET LR6 {{ cr.tail }}.H ; INC LR9 1 ;;
    ADD LR3 LR3 LR6 ; INC LR10 1 ; BEQ LR9 LR15 transpose_next_batch ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLT.S LR10 LR6 transpose_32 ;;
    SET LR10 CR0 ; INC LR7 1 ; B transpose_32 ;;
transpose_next_batch:
    SET LR6 {{ cr.tail }}.H ; SET LR8 LR15 ;;
rewind_output:
    SUB LR3 LR3 LR6 ; DEC LR8 1 ; BNE LR8 CR1 rewind_output ;;
    SET LR8 LR14 ;;
add_tiles:
    INC LR3 1 ; DEC LR8 128 ;;
    BLT.S CR0 LR8 add_tiles ;;
    SET LR8 LR3 ;;
channel_mod:
    BLT.S LR8 LR6 channel_mod_done ;;
channel_mod_loop:
    SUB LR8 LR8 LR6 ; BLT.S LR6 LR8 channel_mod_loop ;;
channel_mod_done:
    BNE LR8 CR0 channel_ready ;;
    SET LR8 LR15 ;;
    DEC LR8 1 ; BEQ LR8 CR0 channel_ready ;;
advance_batch:
    ADD LR3 LR3 LR6 ; DEC LR8 1 ; BNE LR8 CR1 advance_batch ;;
channel_ready:
    SET LR8 LR14 ;;
advance_input:
    ADD LR2 LR2 {{ cr.K }} ; DEC LR8 1 ; BNE LR8 CR1 advance_input ;;
    BLT.S LR2 LR1 transpose_batch ;;
    HALT ;;
{% endif %}
