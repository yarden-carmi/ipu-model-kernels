{% set tiles = s0_n // 128 %}
{% set f = cr.widths ~ '.L' %}
{% set one = cr.widths ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% macro store(fmt, offset, ds=f, act='identity') -%}
ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ fmt }} {{ cr.tmp }} {{ offset }}
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
{% for i in range(5) %}
    {% if i %}INC LR15 1 ;{% endif %} LD.LUT {{ i }} CR0 LR15 ;;
{% endfor %}
    INC LR7 1 ; INC LR6 {{ s0_m }} ;;
row:
    SET LR4 CR0 ; SET LR10 LR7 ; SET LR12 LR7 ;;
    DEC LR10 2 ; DEC LR4 1 ;;
{% for t in range(tiles) %}
    SET LR2 LR5 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    INC LR3 {{ s0_k // in0_d3 }} ; INC LR8 {{ in0_d3 - 2 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ;;
chunk_{{ t }}:
    SET LR1 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR1 1 ;;
mac_{{ t }}:
    MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR1 LR8 mac_{{ t }} ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR1 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR2 1 ; DEC LR3 1 ; BNE LR3 CR1 chunk_{{ t }} ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ; INC LR10 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qr }} ; ACC.ADD ; {{ store(q, 'LR12') }} ; ADD LR15 LR12 {{ cr.plane }} ;;
    LD.MULT R0 LR12 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; {{ store(q, 'LR15') }} ;;
    INC LR12 1 ;;
{% endfor %}
    SET LR5 LR2 ; SET LR9 LR7 ; LD.MULT R0 LR0 {{ cr.gain }} ;;
    DEC LR9 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM.FIRST LR0 {{ one }} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ; INC LR9 1 ;;
{% for t in range(tiles) %}
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }}{% if not loop.last %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ; INC LR9 1{% endif %} ;;
{% endfor %}
    {{ store(q, 'LR0', one, 'rsqrt') }} ; SET LR9 LR7 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{ tiles }} ;;
{% for t in range(tiles) %}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ; ADD LR15 LR9 {{ cr.plane }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; {{ store(q, 'LR9') }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR13 {{ cr.gain }} ; INC LR13 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR14 {{ cr.gain }} ; INC LR14 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; {{ store(q, 'LR9') }} ; ADD LR15 LR9 {{ cr.plane }} ;;
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; {{ store(q, 'LR15') }} ;;
    INC LR9 1 ;;
{% endfor %}
    SET LR7 LR12 ; DEC LR6 1 ; BNE LR6 CR1 row ;;

{# Gather one output channel across all token rows. #}
    SET LR11 CR0 ; SET LR8 CR0 ; SET LR14 CR0 ;;
    INC LR8 127 ;;
{% for t in range(tiles) %}
    SET LR1 CR0 ;;
channel_{{ t }}:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    INC LR2 {{ t + 1 }} ; INC LR6 {{ s0_m - 1 }} ; DEC LR3 1 ;;
    LD.MULT R0 LR2 {{ cr.tmp }} ; ADD LR15 LR2 {{ cr.plane }} ;;
gather_{{ t }}:
    MULT.EE LR1 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM.FIRST LR3 {{ one }} ; INC LR3 1 ; LD.MULT R0 LR15 {{ cr.tmp }} ; BEQ LR6 CR0 gather_last_{{ t }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR3 {{ one }} ; LD.MULT R0 LR2 {{ cr.tmp }} ; INC LR2 {{ tiles }} ; INC LR15 {{ tiles }} ; DEC LR6 1 ; B gather_{{ t }} ;;
gather_last_{{ t }}:
    MULT.EE LR1 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR3 {{ one }} ; {{ store(qo, 'LR0', cr.reduction ~ '.H') }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR14 {{ cr.live }} ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ qo }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.reduction }}.H {{ qo }} {{ cr.out0 }} LR11 ;;
    INC LR11 1 ; INC LR1 1 ; BLT.S LR1 LR8 channel_{{ t }} ;;
    INC LR14 1 ;;
{% endfor %}
    HALT ;;
