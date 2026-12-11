{% set ds = cr.ds_pair ~ '.L' %}
{% set one = cr.ds_pair ~ '.H' %}
{% set qs = cr.scratch_qf ~ '.L' %}
{% set qe = cr.scratch_qf ~ '.H' %}
{% set block = s0_k if 128 % s0_k == 0 else 32 %}
{% macro lut(table) %}
    SUB LR14 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR14 ; INC LR14 1 ;;
{% endfor %}
{% endmacro %}
{% macro mac(first=false) %}MULT.RC.VE LR0 LR9 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR13 CR0 ;;
head:
    SET LR1 LR4 ; SET LR2 CR0 ;;
row:
    SUB LR9 LR5 CR1 ; SUB LR7 LR6 CR1 ; SET LR14 LR1 ;;
    LD.MULT R0 LR14 {{ cr.in0 }} ;;
{% for chunk in range(s0_k // block) %}
    SET LR8 LR7 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; INC LR7 1 ;;
    INC LR8 {{ block - 1 }} ;;
    {{ mac(loop.first) }} ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; INC LR7 1 ; INC.MODP2 LR9 CR1 7 ;;
dot_{{ chunk }}:
    {{ mac() }} ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; INC LR7 1 ; INC LR9 1 ; BLT.S LR7 LR8 dot_{{ chunk }} ;;
    {{ mac() }} ; INC.MODP2 LR9 CR1 7 {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ ds }} {{ qs }} {{ cr.tmp }} LR0 ; LD.MULT R0 LR2 {{ cr.bias }}{% endif %} ;;
{% if not loop.last %}
    SET LR8 CR0 ;;
    INC LR8 127 ;;
    BNE LR9 LR8 next_{{ chunk }} ;;
    INC LR14 1 ;;
    LD.MULT R0 LR14 {{ cr.in0 }} ;;
next_{{ chunk }}:
{% endif %}
{% endfor %}
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; INC.MODP2 LR9 CR1 7 ;;
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ ds }} {{ qs }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qs }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qs }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qs }} ; AGG.MAX.FIRST LR0 {{ ds }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ qs }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ lut(cr.lut_exp2) }}
    {# Broadcast the maximum, not the padded scalar row. #}
    MULT.EE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ qs }} ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ qs }} ; ACC.ADD ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ qe }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
{{ lut(cr.lut_reciprocal) }}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qe }} ; AGG.SUM.FIRST LR0 {{ ds }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ qe }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ qe }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ;;
{% set stride = (in0_d2 + 127) // 128 %}
{% if stride > 128 %}    INC LR1 128 ;;
{% endif %}
    INC LR3 1 ; INC LR1 {{ (stride - 1) % 128 + 1 }} ; BLT.S LR2 LR12 row ;;
    BEQ LR3 LR15 done ; SET LR14 CR0 ; INC LR13 1 ;;
    INC LR14 {{ s0_k }} ; SET LR5 LR9 ; SET LR8 CR0 ;;
    ADD LR6 LR6 LR14 ; INC LR8 {{ out0_d1 }} ;;
    {# The last query chunk records the final lane; count crossed rows. #}
{% if s0_k == 128 %}
    INC LR4 1 ;;
{% else %}
    BGE.S LR5 LR14 head_advanced ;;
    INC LR4 1 ;;
{% endif %}
head_advanced:
    BLT.S LR13 LR8 head ;;
    ADD LR4 LR4 LR10 ; ADD LR6 LR6 LR11 ; SET LR13 CR0 ;;
    SET LR5 CR0 ; B head ;;
done:
    HALT ;;
