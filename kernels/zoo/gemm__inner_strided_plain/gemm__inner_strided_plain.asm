{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.calcq ~ '.L' %}
{% set full = cr.sizes ~ '.L' %}
{% set tail = cr.sizes ~ '.H' %}
{% set fast = s0_k % in0_d3 == 0 and in0_d3 in [32, 64, 128] %}
{% macro v(op, fmt=q) -%}
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}
{%- endmacro %}
{% macro load() -%}
LD.MULT.CYCLIC LR4 {{ cr.weight }} LR0 ; INC LR4 1
{%- endmacro %}
{% macro mac(suffix='') %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; {{ load() }} ; INC LR6 1{{ suffix }} ;;
{% endmacro %}
{% for i in range(5) %}
    {% if i %}INC LR15 1 ;{% endif %} LD.LUT {{ i }} CR0 LR15 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR1 {{ cr.minusone }} ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ;; INC LR10 128 ;;
    ADD LR15 {{ lr.tiles }} {{ lr.tiles }} ;;
row:
    # The weight stream starts one row ahead of each MAC, with one guard row at the end.
    SET LR4 {{ cr.minusone }} ; SET LR8 CR0 ; SET LR9 {{ lr.tiles }} ;;
    {{ load() }} ; DEC LR8 1 ; DEC LR9 1 ;;
tile:
    SET LR5 LR2 ; SET LR6 LR3 ; SET LR7 {{ cr.s0_k }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR5 {{ cr.in0 }} ; {% if fast %}SET LR6 {{ cr.minusone }}{% else %}DEC LR6 1{% endif %} ;;
{% if fast %}
{% for grp in range(in0_d3 // 32) %}
{% for i in range(32) %}
{% set p = grp * 32 + i %}
    {{ mac(' ; DEC LR7 ' ~ in0_d3 if p == in0_d3 - 3 else ' ; INC LR5 1' if p == in0_d3 - 2 else ' ; BNE LR7 CR0 chunk' if p == in0_d3 - 1 else '') }}
{% endfor %}
{% endfor %}
{% else %}
    ADD LR12 LR6 LR7 ;;
    DEC LR12 1 ;;
    BLT.S LR12 {{ cr.last_lane }} lane ;;
    SET LR12 {{ cr.last_lane }} ;;
lane:
    {{ mac(' ; DEC LR7 1 ; BLT.S LR6 LR12 lane') }}
    BEQ LR12 {{ cr.last_lane }} last_lane ;;
    INC LR6 1 ; B residual ;;
last_lane:
    INC LR5 1 ; SET LR6 CR0 ; BNE LR7 CR0 chunk ;;
{% endif %}
residual:
    # Keep the residual add in FP32; split only the sum that must survive the row reduction.
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ; INC LR8 1 ; INC LR9 1 ;;
    {{ v('ADD', qr) }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    {{ v('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9 ;;
    ADD LR12 LR8 CR1 ;;
    BLT.S LR12 {{ lr.tiles }} tile ;;
    SET LR2 LR5 ; SET LR3 {% if fast %}CR0{% else %}LR6{% endif %} ; SET LR8 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
square:
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR8 1 ;;
    BLT.S LR8 {{ lr.tiles }} square ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR15 ;;
    LD.MULT R0 LR15 {{ cr.tmp }} ; SET LR8 LR15 ;;
    LD.MULT.CYCLIC LR8 {{ cr.norm }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.norm }} ;;
    {{ v('ADD') }} ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR15 ;;
    SET LR8 CR0 ; SET LR9 {{ lr.tiles }} ; SUB LR11 LR1 {{ lr.tiles }} ;;
normalize:
    # Multiply both sum digits by both gain digits, then apply the shared inverse RMS.
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR8 {{ cr.norm }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR9 {{ cr.norm }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9 ; LD.MULT R0 LR15 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR10 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 1 ; INC LR9 1 ;;
    MULT.RC.VE LR10 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD {% if out0_d2 % 128 %}; BEQ LR8 {{ lr.tiles }} tail_store{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR11 ; INC LR11 1 ; BLT.S LR8 {{ lr.tiles }} normalize ;;
{% if out0_d2 % 128 %}
    B next_row ;;
tail_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ qo }} {{ cr.out0 }} LR11 ; INC LR11 1 ;;
next_row:
{% endif %}
    DEC {{ lr.s2_rows }} 1 ; BNE {{ lr.s2_rows }} CR1 row ;;
    HALT ;;
