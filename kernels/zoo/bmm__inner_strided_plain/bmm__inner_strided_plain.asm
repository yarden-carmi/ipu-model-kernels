{% set d = cr.width ~ '.L' %}
{% set k = cr.width ~ '.H' %}
{% set one = cr.one_q ~ '.L' %}
{% set sq = cr.one_q ~ '.H' %}
{% set uq = cr.uq ~ '.L' %}
{% set stride = cr.uq ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% macro lut(base) %}
    SET LR14 CR0 ;;
    DEC LR14 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR14 ; INC LR14 1 ;;
{% endfor %}
{% endmacro %}
{% macro mac(mask) -%}
    MULT.RC.VV LR0 R0 {{ mask }} LR0 {{ k }} {{ iq }} ; AGG.SUM.FIRST LR10 {{ k }} ;
{%- endmacro %}
{% macro save() %}
    {# Store successive quantization residuals rather than round logits to
       a single NX8 plane. Keep the subtraction in the FP32 accumulator. #}
    ACTIVATE.QUANTIZE identity {{ d }} {{ sq }} {{ cr.tmp }} LR0 ; SET LR10 CR0 ;;
{% for j in range(3) %}
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ sq }} ; ACC.SUB ; INC LR10 1 ; ACTIVATE.QUANTIZE identity {{ d }} {{ sq }} {{ cr.tmp }} LR10 ;;
{% endfor %}
{% endmacro %}
{% macro restore(coeff, adjust='') %}
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR10 CR0 ;;
    MULT.VE LR0 {{ coeff }} 0 LR0 {{ d }} {{ sq }} ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
{% if adjust %}
    MULT.EE LR15 {{ coeff }} 0 LR0 {{ d }} {{ adjust }} ; ACC.SUB ;;
{% endif %}
{% for j in range(3) %}
    MULT.VE LR0 {{ coeff }} 0 LR0 {{ d }} {{ sq }} ; ACC.ADD ; {% if not loop.last %}INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR1 {{ (out0_d1*s0_k)//128 }} ; INC LR3 {{ (out0_d1*s0_k)%128 }} ; SET LR6 CR0 ;;
    INC LR6 {{ s0_b }} ; SET LR15 CR0 ;;
    INC LR15 128 ;;
{% if s0_k == 64 %}
    {# Q and K head halves line up; mask the unrelated features in place. #}
    SET LR14 CR0 ;;
    INC LR14 2 ; LD.MASK LR14 {{ cr.bias }} ;;
{% endif %}
head:
    SET LR7 LR4 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR9 {{ s0_m }} ; INC LR8 3 ;;
row:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; SET LR11 LR1 ; SET LR10 CR0 ; SET LR12 CR0 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR13 CR0 ;;
{% if s0_n > 1 %}
    DEC LR10 1 ; INC LR12 {{ s0_n - 2 }} ;;
    DEC LR12 1 ;;
{% endif %}
{% macro dots(mask) %}
key_loop_{{ mask }}:
{% if s0_n > 1 %}
    {{ mac(mask) }} ADD LR11 LR11 {{ stride }} ; INC LR10 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ; BLT.S LR10 LR12 key_loop_{{ mask }} ;;
{% endif %}
    {{ mac(mask) }} {% if s0_n > 1 %}INC LR10 1 ;{% endif %} LD.MULT R0 LR8 {{ cr.bias }} ;;
{% endmacro %}
{% if s0_k == 64 %}
    BNE LR2 CR0 key_loop_2 ;;
{{ dots(1) }}
    B bias_add ;;
{{ dots(2) }}
bias_add:
{% else %}
{{ dots(0) }}
{% endif %}
{% for j in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ sq }} ; ACC.ADD ; INC LR8 1 ; {% if not loop.last %}LD.MULT R0 LR8 {{ cr.bias }} ;{% endif %} ;;
{% endfor %}
{{ save() }}
    INC LR13 4 ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ sq }} ; AGG.MAX.FIRST LR0 {{ d }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ sq }} {{ cr.tmp }} LR13 ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ sq }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ sq }} ; ACC.MAX ; INC LR13 1 ; ACTIVATE.QUANTIZE identity {{ d }} {{ sq }} {{ cr.tmp }} LR13 ;;
    LD.MULT R0 LR13 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.bound }} 0 LR0 {{ d }} {{ sq }} ; AGG.MAX.FIRST LR0 {{ d }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ sq }} {{ cr.tmp }} LR13 ;;
    DEC LR13 1 ; LD.MULT R1 LR13 {{ cr.tmp }} ;;
{{ restore('CR1', sq) }}
    INC LR13 1 ; LD.MULT R1 LR13 {{ cr.tmp }} ; SET LR11 CR0 ;;
    MULT.EE LR15 CR1 0 LR0 {{ d }} {{ sq }} ; ACC.ADD ; LD.MULT R1 LR11 {{ cr.bias }} ;;
    SET LR12 CR0 ; INC LR13 1 ;;
    INC LR12 15 ;;
refine:
    {# Recenter by a conservative lower estimate of the positive maximum.
       The negative floor cannot affect a probability on the NX8 grid.
       Re-encode after each shift so the residual planes gain precision. #}
    MULT.VE LR15 CR1 0 LR0 {{ d }} {{ sq }} ; ACC.MAX ; ACTIVATE.QUANTIZE relu {{ d }} {{ uq }} {{ cr.tmp }} LR13 ;;
{{ save() }}
    LD.MULT R0 LR13 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.lower }} 0 LR0 {{ d }} {{ uq }} ; AGG.MAX.FIRST LR0 {{ d }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ uq }} {{ cr.tmp }} LR13 ;;
    LD.MULT R1 LR13 {{ cr.tmp }} ;;
{{ restore('CR1', uq) }}
    LD.MULT R1 LR11 {{ cr.bias }} ; DEC LR12 1 ; BNE LR12 CR1 refine ;;
    MULT.VE LR15 CR1 0 LR0 {{ d }} {{ sq }} ; ACC.MAX ;;
{{ save() }}
{{ lut(cr.lut_exp2) }}
    INC LR11 1 ; LD.MULT R1 LR11 {{ cr.bias }} ;;
{{ restore(cr.loghi, sq) }}
    ACTIVATE.QUANTIZE exp2 {{ d }} {{ uq }} {{ cr.tmp }} LR0 ;;
{{ lut(cr.lut_reciprocal) }}
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ uq }} ; AGG.SUM.FIRST LR0 {{ d }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ uq }} {{ cr.tmp }} LR13 ;;
    LD.MULT R1 LR13 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ d }} {{ uq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; ADD LR7 LR7 {{ stride }} ;;
    DEC LR9 1 ; BNE LR9 CR1 row ;;
    DEC LR6 1 ; BEQ LR6 CR1 done ;;
    INC LR2 {{ s0_k }} ; INC LR3 {{ s0_k }} ;;
    BLT.S LR2 LR15 next_key ;;
    DEC LR2 128 ; INC LR4 1 ;;
next_key:
    BLT.S LR3 LR15 head ;;
    DEC LR3 128 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
