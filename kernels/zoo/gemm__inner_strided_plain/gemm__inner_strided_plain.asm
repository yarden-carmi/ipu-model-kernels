{% set tiles = (s0_n + 127) // 128 %}
{% set full = cr.full_tail ~ '.L' %}
{% set tail = cr.full_tail ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set q = cr.scratch_q ~ '.L' %}
{% set one = cr.scratch_q ~ '.H' %}
{% macro weight() -%}
INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0
{%- endmacro %}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; {{ weight() }} ; INC LR3 1 ; DEC LR7 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; {{ weight() }} {{ extra }} ;;
{% endmacro %}
{% for i in range(5) %}
    {% if i %}INC LR15 1 ;{% endif %} LD.LUT {{ i }} CR0 LR15 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ; SET LR14 {{ cr.rows }} ;;
    SET LR12 LR1 ;;
    INC LR12 128 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR10 LR5 ;;
    DEC LR4 1 ; INC LR6 {{ tiles }} ; SET LR11 CR0 ;;
    {{ weight() }} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; {{ weight() }} ; SET LR2 LR8 ; SET LR3 LR9 ;;
    SET LR7 {{ cr.s0_k }} ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% if s0_k % in0_d3 == 0 %}
    SET LR3 LR9 ;;
{% if in0_d3 <= 32 %}
{% for i in range(in0_d3) %}{{ mac() }}{% endfor %}
{% else %}
lane:
    {{ mac(' ; BLT.S LR3 ' ~ cr.last_lane ~ ' lane') }}
    {{ mac() }}
{% endif %}
    INC LR2 1 ; BNE LR7 CR0 chunk ;;
    SET LR3 LR9 ;;
{% else %}
lane:
    {{ mac(' ; BLT.S LR3 ' ~ cr.last_lane ~ ' partial') }}
    BEQ LR7 CR0 finish_tile ;;
    {{ mac() }}
    INC LR2 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
    BNE LR7 CR0 chunk ;;
    B finish_tile ;;
partial:
    BNE LR7 CR0 lane ;;
{% endif %}
finish_tile:
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR11 ;;
    LD.MULT R0 LR11 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR11 ;;
    INC LR11 1 ; INC LR10 1 ; DEC LR6 1 ;;
    BNE LR6 CR0 tile ;;
    SET LR8 LR2 ; SET LR9 LR3 ; SET LR11 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% for i in range(tiles) %}
    {% set ds = tail if loop.last else full %}
    LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} ; LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }} ;;
    MULT.RC.VS LR1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }} ; INC LR11 1 ;;
{% endfor %}
    LD.MULT R0 LR11 {{ cr.norm }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ one }} {{ q }} ; AGG.SUM LR0 {{ one }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR11 ;;
    LD.MULT R0 LR11 {{ cr.tmp }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR11 ;;
    LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR1 ;;
    SET LR11 CR0 ;;
{% for i in range(tiles) %}
    {% set ds = tail if loop.last else full %}
    LD.MULT R0 LR11 {{ cr.tmp }} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; DEC LR11 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR11 ;;
    LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR11 ;;
    LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR12 ;;
    DEC LR11 1 ; LD.MULT R0 LR11 {{ cr.norm }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.norm }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR11 1 ; INC LR5 1 ;;
{% endfor %}
    DEC LR14 1 ;;
    BNE LR14 CR0 row ;;
    HALT ;;
