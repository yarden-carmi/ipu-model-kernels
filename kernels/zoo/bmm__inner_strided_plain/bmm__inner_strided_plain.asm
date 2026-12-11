{% set tiles = (s1_n + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_in1 ~ '.L' %}
{% set root = cr.soft_q ~ '.H' %}
{% set one = cr.soft_q ~ '.L' %}
{% macro lut(base) %}
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR7 ; INC LR7 1 ;;
{% endfor %}
{% endmacro %}
{% macro tile(i, ds) %}
    SET LR4 LR2 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    {% if i %}INC LR4 {{ i }} ;;{% endif %}
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 {% if s0_k > 2 %}; INC LR6 {{ s0_k-2 }}{% endif %} ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ ds }} {{ qb }} ; ACC.ADD.FIRST {% if s0_k > 1 %}; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; INC LR4 {{ tiles }}{% endif %} ;;
    {% if s0_k > 2 %}
dot_{{ i }}:
    MULT.RC.VE LR0 LR5 0 LR0 {{ ds }} {{ qb }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ; INC LR4 {{ tiles }} ; INC LR5 1 ; DEC LR6 1 ; BLT.S CR1 LR6 dot_{{ i }} ;;
    {% endif %}
    {% if s0_k > 1 %}MULT.RC.VE LR0 LR5 0 LR0 {{ ds }} {{ qb }} ; ACC.ADD ; INC LR5 1 ;;{% endif %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR7 ;;
    INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
head:
    SET LR9 {{ cr.s0_m }} ; ADD LR1 LR11 LR10 ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR7 CR1 ;;
{% for i in range(tiles) %}
{{ tile(i, cr.widths ~ ('.H' if loop.last else '.L')) }}
{% endfor %}
{{ lut(cr.lut_exp2) }}
{% macro softmax_pass(pass) %}
    SET LR7 CR1 ;;
{% for i in range(tiles) %}
{% set ds = cr.widths ~ ('.H' if loop.last else '.L') %}
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
{% if pass == 'max' %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR0 {{ ds }} {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR0{% endif %} ;;
{% elif pass == 'exp' %}
    MULT.RC.VE LR0 {{ cr.log }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.EE LR0 {{ cr.log }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ root }} {{ cr.tmp }} LR7 ;;
{% elif pass == 'sum' %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ root }} ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR0 {{ ds }} {% if loop.last %}; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ root }} {{ cr.tmp }} LR0{% endif %} ;;
{% else %}
    MULT.RC.VE LR0 LR15 0 LR0 {{ ds }} {{ root }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.tiny }} 0 LR0 {{ ds }} {{ root }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 if act_out0 | default('identity') != 'identity' else 'relu' }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endif %}
    {% if not loop.last %}INC LR7 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{{ softmax_pass('max') }}
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ softmax_pass('exp') }}
{{ lut(cr.lut_reciprocal) }}
{{ softmax_pass('sum') }}
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
{{ softmax_pass('normalize') }}
    ADD LR1 LR1 LR8 ; DEC LR9 1 ; BNE LR9 CR1 row ;;
    ADD LR2 LR2 LR12 ; DEC LR14 1 ; INC LR10 1 ; BEQ LR14 CR1 done ;;
    BLT.S LR10 LR8 head ;;
    SET LR10 CR0 ; ADD LR2 LR2 LR13 ; SUB LR11 LR1 LR10 ;;
    INC LR11 1 ; B head ;;
done:
    HALT ;;
