{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set root = cr.scratch_qf ~ '.L' %}
{% set work = cr.scratch_qf ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{# Unroll only short chunk scans; the outer row traversal stays dynamic. #}
{% set chunks = (n + 127) // 128 %}
{% set short = chunks <= 4 %}
{% set batch = 64 %}
{% set phases = 1 %}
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
    SET LR8 {{ cr.K }} ;;
    DEC LR8 1 ;;
    SUB LR7 LR8 CR1 ;;

{% if chunks == 3 %}
{# Process nine rows per tile, retaining each row's three roots in cyclic
   registers across reduction and normalization. #}
    SET LR9 {{ cr.M }} ; SET LR5 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
    INC LR5 27 ;;
    BLT.S LR9 LR5 tile ;;
    DEC LR9 27 ;;
fast_tile:
{{ lut(cr.lut_exp2) }}
    SET LR3 CR0 ; SET LR1 CR1 ; SET LR15 CR0 ;;
    SET LR6 CR0 ;;
    INC LR6 5 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR12 LR2 CR1 ; DEC LR3 1 ;;
fast_exp:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR0 {{ full }} ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX LR0 {{ full }} ; LD.MULT R0 LR12 {{ cr.in0 }} ; INC LR12 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR12 1 ;;
{% for ds in [full, full, tail] %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST {% if loop.first %}; LD.MULT R1 LR1 {{ cr.tmp }} ; ADD LR2 LR2 {{ cr.K }}{% endif %} ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR10 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 ; INC LR3 1 {% if not loop.last %}; LD.MULT R0 LR12 {{ cr.in0 }} {% if not loop.first %}; INC LR12 1{% endif %}{% else %}; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR12 LR2 CR1{% endif %} ;;
{% endfor %}
    INC LR15 3 ; BLT.S LR15 LR5 fast_exp ;;
{{ lut(cr.lut_reciprocal) }}
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR10 ; INC LR3 1 ;;
fast_norm:
    MULT.RC.VS LR10 0 LR0 {{ full }} {{ root }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR11 ; INC LR3 1 ;;
    MULT.RC.VS LR11 0 LR0 {{ full }} {{ root }} ; AGG.SUM LR0 {{ full }} ; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR0 ; INC LR3 1 ;;
    MULT.RC.VS LR0 0 LR0 {{ tail }} {{ root }} ; AGG.SUM LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.H {{ root }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{% for slot, ds, idx in [('LR10',full,'LR0'),('LR11',full,'LR1'),('LR0',tail,'LR1')] %}
    MULT.RC.VE {{ slot }} LR10 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ root }} {{ cr.tmp }} {{ idx }} ;;
    LD.MULT R0 {{ idx }} {{ cr.tmp }} ;;
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR4 ; INC LR4 1 {% if loop.last %}; LD.MULT.CYCLIC LR3 {{ cr.roots }} LR10 ; INC LR3 1 ; BLT.S LR3 LR5 fast_norm{% endif %} ;;
{% endfor %}
    BLT.S LR2 LR9 fast_tile ;;
    BEQ LR2 {{ cr.M }} fast_done ; SET LR2 {{ cr.M }} ; SET LR4 {{ cr.M }} ;;
    DEC LR2 30 ; DEC LR4 31 ; B fast_tile ;;
fast_done:
    HALT ;;
{% endif %}

{% macro scan(label) %}
{% if short %}
    SET LR4 LR2 ; SET LR3 LR14 ;;
{% for i in range(chunks) %}
{{ caller(tail if loop.last else full, loop.last, loop.first) }}
{% endfor %}
{% else %}
    SET LR4 LR2 ; SET LR3 CR0 ;;
    BEQ LR8 CR0 {{ label }}_tail ;;
{{ label }}_full:
{{ caller(full, false, true) }}
{{ label }}_tail:
{{ caller(tail, true, true) }}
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
    INC LR7 {{ batch * chunks }} ;;
    BLT.S LR7 {{ cr.M }} tile_limit ;;
    SET LR7 {{ cr.M }} ;;
tile_limit:
{% else %}
row:
{% endif %}
{{ lut(cr.lut_exp2) }}
{% if short %}
exp_row:
{% endif %}
    SET LR6 CR0 ; SET LR1 CR1 ; SET LR4 LR2 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR6 5 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
{% if phases > 1 %}    INC LR6 3 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR11 ;;{% endif %}
{% if short %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }}{% if not loop.last %} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }}{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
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
    LD.MULT R1 LR1 {{ cr.tmp }} ;;

{% call(ds,last,first) scan('exp') %}
{% if first or phases == 1 %}
    LD.MULT R0 LR4 {{ cr.in0 }}{% if short and not first and phases == 1 %} ; INC LR3 1{% endif %} ;;
{% endif %}
{% for coeff in ['LR0','LR13'] %}
    MULT.RC.VV {{ coeff }} R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
    MULT.RC.VE {{ coeff }} LR10 0 LR0 {{ ds }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR3 ; ADD LR5 LR3 {{ cr.K }} ; INC LR4 1{% endif %} ;;
{% endfor %}
{% if phases == 1 and not last and not short %}    INC LR3 1 ; BLT.S LR3 LR7 exp_full ;;
{% endif %}
{% for phase in range(phases - 1) %}
    MULT.RC.VE LR11 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.roots }} LR5{% if not loop.first %} ; ADD LR5 LR5 {{ cr.K }}{% endif %}{% if loop.last %}{{ next_chunk('exp',last) }}{% if short and not last %} ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}{% endif %} ;;
{% endfor %}
{% endcall %}

{% if short %}
    ADD LR2 LR2 {{ cr.K }} ; INC LR14 {{ 2 * chunks }} ;;
    BLT.S LR2 LR7 exp_row ;;
    SET LR2 LR8 ; SET LR14 CR0 ;;
{{ lut(cr.lut_reciprocal) }}
normalize_row:
{% endif %}

{# Average root quantization error by sampling scales across one octave. #}
{% macro weights(ds,reduce=false,last=false) %}
    LD.MULT.CYCLIC LR3 {{ cr.roots }} LR12 ; ADD LR5 LR3 {{ cr.K }} ;;
{% for phase in range(phases) %}
    MULT.RC.VS LR12 0 LR0 {{ ds }} {{ root }} ; {% if reduce %}AGG.SUM LR0 {{ ds }}{% else %}ACC.ADD{% if loop.first %}.FIRST{% endif %}{% endif %}{% if not loop.last %} ; LD.MULT.CYCLIC LR5 {{ cr.roots }} LR12{% if not loop.first %} ; ADD LR5 LR5 {{ cr.K }}{% endif %}{% elif reduce %}{% if last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR0{% else %}{{ next_chunk('sum',last) }}{% endif %}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR6{% endif %} ;;
{% endfor %}
{% endmacro %}
{{ clear('; SET LR1 CR1' if short else '') }}
{% call(ds,last,first) scan('sum') %}
{{ weights(ds,true,last) }}
{% endcall %}

{# Split the sum and refine the reciprocal using its rounding residual. #}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ work }} ; ACC.SUB ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ work }} {{ cr.tmp }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ;;
{% if not short %}{{ lut(cr.lut_reciprocal) }}{% endif %}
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

{% call(ds,last,first) scan('normalize') %}
{{ weights(ds) }}
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ work }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ work }} {{ cr.tmp }} LR6 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD.FIRST ; LD.MULT R1 LR6 {{ cr.tmp }} ;;
    MULT.RC.VV LR10 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.RC.VV LR11 R1 0 LR0 {{ ds }} {{ work }} ; ACC.ADD ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ work }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR5 ; SET LR5 LR4 ; INC LR4 1{{ next_chunk('normalize',last) }} ;;
{% endcall %}
{% if short %}
    ADD LR2 LR2 {{ cr.K }} ; INC LR14 {{ 2 * chunks }} ;;
    BLT.S LR2 LR7 normalize_row ;;
    BLT.S LR2 {{ cr.M }} tile ;;
{% else %}
    ADD LR2 LR2 {{ cr.K }} ;;
    BLT.S LR2 {{ cr.M }} row ;;
{% endif %}
    HALT ;;
