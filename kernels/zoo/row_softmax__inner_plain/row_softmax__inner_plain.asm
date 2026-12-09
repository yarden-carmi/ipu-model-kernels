{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set work = cr.scratch_qf ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{# Unroll only short chunk scans; the outer row traversal stays dynamic. #}
{% set chunks = (n + 127) // 128 %}
{% set short = chunks <= 12 %}
{% set batch = 1182 if chunks <= 2 else (16 if chunks > 4 else 192) %}
{% set phases = 1 %}
{% set map_ids = namespace(value=0) %}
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
{% macro clear(extra='') %}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST {{ extra }} ;;
{% endmacro %}
{# Generate the dyadic coefficients for log2(e)/2 and a root scale. #}
{% macro coefficient(power,count,slot) %}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',power) }}
power_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; DEC LR6 1 ; BLT.S CR1 LR6 power_{{ slot }} ;;
{{ imm('LR1',slot) }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
{{ clear() }}
{{ imm('LR6',count) }}
count_{{ slot }}:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR6 1 ; BLT.S CR1 LR6 count_{{ slot }} ;;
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
{{ coefficient(2,3,5) if n <= 128 else coefficient(5,23,5) }}
{{ coefficient(13,21,6) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR13 ;;
{% if n <= 128 %}{{ coefficient(5,1,8) }}{% endif %}
{% if n <= 128 or not short %}{{ coefficient(10,1,10) }}{% endif %}
    SET LR8 {{ cr.K }} ;;
    DEC LR8 1 ;;
    SUB LR7 LR8 CR1 ;;

{% macro scan(label) %}
{% if short and label == 'exp' %}
    SET LR4 LR2 ; SET LR3 LR14 {% if label == 'exp' %}; LD.MULT R1 LR1 {{ cr.tmp }}{% else %}; LD.MULT.CYCLIC LR14 {{ cr.roots }} LR12 ; SET LR1 CR1{% endif %} ;;
{% elif short %}
{% for i in range(chunks) %}
{{ caller(tail if loop.last else full, loop.last, loop.first) }}
{% endfor %}
{% endif %}
{% if short and label == 'exp' %}
{% for i in range(chunks) %}
{{ caller(tail if loop.last else full, loop.last, loop.first) }}
{% endfor %}
{% else %}
{% if not short %}
    SET LR4 LR2 ; SET LR3 CR0 ;;
    BEQ LR8 CR0 {{ label }}_tail ;;
{{ label }}_full:
{{ caller(full, false, true) }}
{{ label }}_tail:
{{ caller(tail, true, true) }}
{% endif %}
{% endif %}
{% endmacro %}
{% macro next_chunk(label,last) %}{% if not last %} ; INC LR3 1{% if not short %} ; BLT.S LR3 LR7 {{ label }}_full{% endif %}{% endif %}{% endmacro %}
{% macro maximum(ds,first) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR0 {{ ds }} ; INC LR4 1 ;;
{% endmacro %}

{# Short rows share LUT loads across a tile. LR14 addresses its root pairs,
   LR8/LR7 delimit the tile in input/output row coordinates. #}
{% if short %}
tile:
    SET LR8 LR2 ; SET LR7 LR2 ; SET LR14 CR0 ;;
{% if batch * chunks > 510 %}
{% set parts = (batch * chunks + 254) // 255 %}
{% for i in range(parts) %}    INC LR7 {{ (batch * chunks) // parts + (1 if i < (batch * chunks) % parts else 0) }} ;;
{% endfor %}
{% elif batch * chunks > 255 %}    INC LR7 {{ (batch * chunks) // 2 }} ;;
    INC LR7 {{ (batch * chunks) - (batch * chunks) // 2 }} ;;
{% else %}    INC LR7 {{ batch * chunks }} ;;
{% endif %}
    BLT.S LR7 {{ cr.M }} tile_limit ;;
    SET LR7 {{ cr.M }} ;;
tile_limit:
{% else %}
row:
{% endif %}
{{ lut(cr.lut_exp2) }}
{% if short and n > 128 %}
    SET LR6 CR0 ; SET LR1 CR1 ; SUB LR5 LR7 {{ cr.K }} ;;
    INC LR6 5 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endif %}
{% if short %}
exp_row:
{% endif %}
{% if not short or n <= 128 %}
    SET LR6 CR0 ; SET LR1 CR1 ; SET LR4 LR2{% if short and n <= 128 %} ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR6 5 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{% endif %}
{% if n <= 128 %}    INC LR6 3 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR11 ;;{% endif %}
{% if short %}
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }}{% if not loop.last %}{% if loop.first and n > 128 %} ; ADD LR4 LR2 CR1{% else %} ; INC LR4 1{% endif %} ; LD.MULT R0 LR4 {{ cr.in0 }}{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% if chunks > 1 %} ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %}{% endif %} ;;
{% endfor %}
{% else %}
    BEQ LR8 CR0 max_single ;;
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
{% if not short %}    LD.MULT R1 LR1 {{ cr.tmp }} ;;{% endif %}

{% call(ds,last,first) scan('exp') %}
{% if not short and (first or phases == 1) %}
    LD.MULT R0 LR4 {{ cr.in0 }}{% if short and not first and phases == 1 %} ; INC LR3 1{% endif %} ;;
{% endif %}
{% for coeff in (['LR0','LR11','LR13'] if n <= 128 else ['LR0','LR13']) %}
    MULT.RC.VV {{ coeff }} R0 0 LR0 {{ ds }} {{ q }} ; ACC.{{ 'SUB' if coeff == 'LR11' else 'ADD' }}{% if loop.first %}.FIRST{% endif %}{% if short and not first and loop.first %} ; INC LR3 1{% endif %}{% if short and n <= 128 and last and loop.last %} ; ADD LR2 LR2 {{ cr.K }} ; INC LR14 {{ 2 * chunks }}{% endif %} ;;
    MULT.RC.VE {{ coeff }} LR10 0 LR0 {{ ds }} {{ q }} ; ACC.{{ 'ADD' if coeff == 'LR11' else 'SUB' }}{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3{% if short and n > 128 and last %} ; ADD LR2 LR2 {{ cr.K }} ; INC LR14 {{ 2 * chunks }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR2 LR5 exp_row{% else %}{% if not short or n <= 128 %} ; ADD LR5 LR3 {{ cr.K }}{% endif %} ; INC LR4 1{% if short and not last %} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}{% if short and n <= 128 and last %} ; BLT.S LR2 LR7 exp_row{% endif %}{% endif %}{% endif %} ;;
{% endfor %}
{% if phases == 1 and not last and not short %}    INC LR3 1 ; BLT.S LR3 LR7 exp_full ;;
{% endif %}
{% for phase in range(phases - 1) %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR5{% if not loop.first %} ; ADD LR5 LR5 {{ cr.K }}{% endif %}{% if loop.last %}{{ next_chunk('exp',last) }}{% if short and not last %} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}{% endif %} ;;
{% endfor %}
{% endcall %}

{% if short %}
    SET LR2 LR8 ; SET LR14 CR0 ;;
{{ lut(cr.lut_reciprocal) }}
normalize_row:
{% endif %}

{# Average root quantization error by sampling scales across one octave. #}
{% macro weights(ds,reduce=false,last=false,first=false) %}
{% if not short %}    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR12 ; ADD LR5 LR3 {{ cr.K }} ;;
{% endif %}
{% for phase in range(phases) %}
    MULT.RC.VS LR12 0 LR0 {{ ds }} {{ root }} ; {% if reduce %}AGG.SUM LR0 {{ ds }}{% else %}ACC.ADD{% if loop.first %}.FIRST{% endif %}{% endif %}{% if not loop.last %} ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR12{% if not loop.first %} ; ADD LR5 LR5 {{ cr.K }}{% endif %}{% elif reduce %}{% if last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR0{% else %}{% if short %} ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR12{% else %}{{ next_chunk('sum',last) }}{% endif %}{% endif %}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR6{% if short and first %} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ; INC LR6 11{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
{{ clear('; SET LR4 LR2 ; SET LR3 LR14 ; SET LR1 CR1 ; LD.MULT.CYCLIC LR14 ' ~ cr.roots ~ ' LR12' if short else '') }}
{% call(ds,last,first) scan('sum') %}
{{ weights(ds,true,last,first) }}
{% endcall %}

{# Split the sum and refine the reciprocal using its rounding residual. #}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ work }} ; ACC.SUB ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.tmp }} ;;
{% if not short %}{{ lut(cr.lut_reciprocal) }}{% endif %}
    MULT.EE LR10 CR1 0 LR0 {{ full }} {{ work }} ; ACC.ADD ; ACTIVATE.QUANTIZE reciprocal {{ full }} {{ work }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR12 ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR6 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR10 ;;
{% if n <= 128 or not short %}
    INC LR6 10 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR12 ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
{% endif %}
    MULT.RC.VE LR10 LR0 0 LR0 {{ full }} {{ work }} ; ACC.SUB ;;
    MULT.RC.VE LR10 LR10 0 LR0 {{ full }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR12 ;;
    MULT.RC.VS LR12 0 LR0 {{ full }} {{ work }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ; SET LR6 CR0{% if short %} ; SET LR4 LR2 ; SET LR3 LR14 ; LD.MULT.CYCLIC LR14 {{ cr.roots }} LR12{% endif %} ;;
{% if not short %}    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ; INC LR6 11 ;;{% endif %}

{% call(ds,last,first) scan('normalize') %}
{{ weights(ds,first=first) }}
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR6 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; LD.MULT R1 LR6 {{ cr.tmp }} ;;
    MULT.RC.VV LR10 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD{% if short and last %} ; ADD LR2 LR2 {{ cr.K }}{% endif %} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD{% if n > 128 and act == 'identity' %} ; ACTIVATE.QUANTIZE relu {{ ds }} {{ qo }} {{ cr.out0 }} LR5 ; SET LR5 LR4 ; INC LR4 1{{ next_chunk('normalize',last) }}{% if short and not last %} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR12{% elif short %} ; INC LR14 {{ 2 * chunks }} ; BLT.S LR2 LR7 normalize_row{% endif %}{% endif %} ;;
{% if n <= 128 %}
    MULT.RC.VV LR11 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD{% if act == 'identity' %} ; ACTIVATE.QUANTIZE relu {{ ds }} {{ qo }} {{ cr.out0 }} LR5 ; SET LR5 LR4 ; INC LR4 1{{ next_chunk('normalize',last) }}{% if short and not last %} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR12{% elif short %} ; INC LR14 {{ 2 * chunks }} ; BLT.S LR2 LR7 normalize_row{% endif %}{% endif %} ;;
{% endif %}
{% if act != 'identity' %}    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ work }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR5 ; SET LR5 LR4 ; INC LR4 1{{ next_chunk('normalize',last) }}{% if short and not last %} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR12{% elif short %} ; INC LR14 {{ 2 * chunks }} ; BLT.S LR2 LR7 normalize_row{% endif %} ;;{% endif %}
{% endcall %}
{% if short %}
    BLT.S LR2 {{ cr.M }} tile ;;
{% else %}
    ADD LR2 LR2 {{ cr.K }} ;;
    BLT.S LR2 {{ cr.M }} row ;;
{% endif %}
    HALT ;;
