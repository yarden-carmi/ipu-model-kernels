{% set q = cr.qf_in0 ~ '.L' %}
{% set w = cr.workfmt ~ '.L' %}
{% set one = cr.workfmt ~ '.H' %}
{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set last = lr.last %}
{% macro lut(base) %}
    SUB LR15 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR15 ; INC LR15 1 ;;
{% endfor %}
{% endmacro %}

{# Store a floating-point expansion, keeping the residual in R_ACC. #}
{% macro split(ds) %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ w }} {{ cr.tmp }} LR8 ;;
{% for i in range(5) %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ w }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ w }} {{ cr.tmp }} LR8 ;;
{% endfor %}
    INC LR8 1 ;;
{% endmacro %}

{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(value.bit_length()-1,-1,-1) %}
{% if not loop.first %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
{% if (value // 2**bit) % 2 %}INC {{ reg }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro logits(ds, tag, count) %}
    SUB LR10 LR0 CR1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    {{ number('LR11', count-1) }}
    LD.MULT R0 LR12 {{ cr.tmp }} ;;
    BEQ LR11 CR0 {{ tag }}_final_dot ;;
{{ tag }}_dot:
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dot }}.L {{ q }} ; AGG.SUM.FIRST LR10 {{ cr.dot }}.L ; INC LR10 1 ; INC LR12 1 ; DEC LR11 1 ; LD.MULT R0 LR12 {{ cr.tmp }} ; BGT.S LR11 CR1 {{ tag }}_dot ;;
{{ tag }}_final_dot:
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dot }}.L {{ q }} ; AGG.SUM.FIRST LR10 {{ cr.dot }}.L ; INC LR10 1 ; INC LR12 1 ;;
    {{ split(ds) }}
{% endmacro %}

{% macro maxrow(ds, mode, first=false, finish=false) %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 {{ 'CR1' if mode == 'max' else cr.neg_guard }} 0 LR0 {{ ds }} {{ w }} ; AGG.MAX{{ '.FIRST' if first else '' }} LR0 {{ ds }} ; INC LR8 6 ; INC LR10 1
    {% if finish %}; ACTIVATE.QUANTIZE {{ 'identity' if mode == 'max' else 'relu' }} {{ one }} {{ w }} {{ cr.tmp }} {{ 'LR11' if mode == 'max' else 'LR12' }}{% endif %} ;;
{% endmacro %}
{% macro scan(mode, tag) %}
    SET LR8 CR0 ; SET LR10 CR0 ; BEQ LR0 {{ last }} {{ tag }}_single ;;
    {{ maxrow(full, mode, true) }}
    BEQ LR10 {{ last }} {{ tag }}_tail ;;
{{ tag }}_full:
    {{ maxrow(full, mode) }}
    BLT.S LR10 {{ last }} {{ tag }}_full ;;
{{ tag }}_tail:
    {{ maxrow(tail, mode, false, true) }}
    B {{ tag }}_done ;;
{{ tag }}_single:
    {{ maxrow(tail, mode, true, true) }}
{{ tag }}_done:
{% endmacro %}
{% macro bounds() %}
    LD.MULT R0 LR11 {{ cr.tmp }} ;;
    SUB LR9 LR3 CR1 ; LD.MULT R1 LR9 {{ cr.tmp }} ;;
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    MULT.EE LR0 {{ cr.neg_guard }} 0 LR0 {{ one }} {{ w }} ; ACC.SUB.FIRST ;;
    MULT.EE LR0 {{ cr.neg_guard }} 0 LR0 {{ one }} {{ w }} ; ACC.MAX ;;
    MULT.EE LR9 {{ cr.exp_floor }} 0 LR0 {{ one }} {{ w }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ one }} {{ w }} {{ cr.tmp }} LR12 ;;
    LD.MULT R1 LR12 {{ cr.tmp }} ;;
    SET LR12 LR9 ;;
{% endmacro %}
{% macro center(ds, final) %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ; SET LR9 LR8 ;;
    MULT.EE LR0 {{ 'CR1' if not final else cr.log }} 0 LR0 {{ ds }} {{ w }} ; ACC.SUB.FIRST ;;
{% for i in range(6) %}
    MULT.RC.VE LR0 {{ 'CR1' if not final else cr.log }} 0 LR0 {{ ds }} {{ w }} ; ACC.ADD {% if i < 5 %}; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ; INC LR9 1 {% endif %} ;;
{% endfor %}
{% if final %}
    MULT.EE LR12 {{ cr.log }} 0 LR0 {{ ds }} {{ w }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ w }} {{ cr.tmp }} LR8 ; INC LR10 1 ;;
    INC LR8 6 ;;
{% else %}
    MULT.EE LR12 CR1 0 LR0 {{ ds }} {{ w }} ; ACC.ADD ; SUB LR9 LR3 CR1 ; LD.MULT R1 LR9 {{ cr.tmp }} ;;
    MULT.EE LR12 {{ cr.exp_floor }} 0 LR0 {{ ds }} {{ w }} ; ACC.MAX ; INC LR10 1 ; ADD LR9 LR11 CR1 ; LD.MULT R1 LR9 {{ cr.tmp }} ;;
    {{ split(ds) }}
{% endif %}
{% endmacro %}
{% macro sumrow(ds, finish=false) %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ w }} ; AGG.SUM LR0 {{ ds }} ; INC LR8 6 ; INC LR10 1
    {% if finish %}; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ w }} {{ cr.tmp }} LR11{% endif %} ;;
{% endmacro %}
{% macro normalize(ds) %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ w }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ w }} {{ cr.tmp }} LR8 ;;
    LD.MULT R1 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ ds }} {{ w }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR8 6 ; INC LR10 1 ;;
    INC LR6 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR14 LR1 ; SET LR2 CR0 ;;
    SET LR1 CR0 ; SET LR6 CR0 ;;
    {{ lut(cr.lut_exp2) }}
    MULT.EE LR0 CR0 0 LR0 {{ one }} {{ w }} ; ACC.ADD.FIRST ; SUB LR9 LR3 CR1 ; ACTIVATE.QUANTIZE exp2 {{ one }} {{ w }} {{ cr.tmp }} LR9 ;;
head:
    SUB LR9 LR1 {{ cr.dot }}.H ; SET LR12 LR3 ;;
    {{ number('LR10', s0_n) }}
pack:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.dot }}.H ; DEC LR10 1 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.dot }}.L {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.dot }}.L {{ q }} {{ cr.tmp }} LR12 ;;
    INC LR12 1 ; BGT.S LR10 CR0 pack ;;
    SET LR4 LR1 ; SET LR5 LR14 ;;
query:
    SET LR8 CR0 ; SET LR12 LR3 ; SET LR15 CR0 ;;
    BEQ LR0 {{ last }} logits_tail ;;
logits_full:
    {{ logits(full, 'full', 128) }}
    INC LR15 1 ;;
    BLT.S LR15 {{ last }} logits_full ;;
logits_tail:
    {{ logits(tail, 'tail', (s0_n-1)%128+1) }}
    SET LR11 LR8 ;;
    # Center around a lower bound before clipping the negative tail. Refining
    # the bound lets the later exponent pass handle large input magnitudes.
    SET LR15 CR0 ;;
    INC LR15 12 ;;
refine:
    ADD LR12 LR11 CR1 ;;
    {{ scan('max', 'max') }}
    {{ bounds() }}
    SET LR8 CR0 ; SET LR10 CR0 ; BEQ LR0 {{ last }} center_tail ;;
center_full:
    {{ center(full, false) }}
    BLT.S LR10 {{ last }} center_full ;;
center_tail:
    {{ center(tail, false) }}
    DEC LR15 1 ; BGT.S LR15 CR1 refine ;;
    {# Recompute both scalar bounds on the final expansion. #}
    ADD LR12 LR11 CR1 ;;
    {{ scan('max', 'finalmax') }}
    {{ bounds() }}
    {{ lut(cr.lut_exp2) }}
    SET LR8 CR0 ; SET LR10 CR0 ; BEQ LR0 {{ last }} exp_tail ;;
exp_full:
    {{ center(full, true) }}
    BLT.S LR10 {{ last }} exp_full ;;
exp_tail:
    {{ center(tail, true) }}
    {{ lut(cr.lut_reciprocal) }}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ w }} ; ACC.ADD.FIRST ; SET LR8 CR0 ; SET LR10 CR0 ; BEQ LR0 {{ last }} sum_tail ;;
sum_full:
    {{ sumrow(full) }}
    BLT.S LR10 {{ last }} sum_full ;;
sum_tail:
    {{ sumrow(tail, true) }}
    LD.MULT R0 LR11 {{ cr.tmp }} ; SET LR8 CR0 ; SET LR10 CR0 ; BEQ LR0 {{ last }} norm_tail ;;
norm_full:
    {{ normalize(full) }}
    BLT.S LR10 {{ last }} norm_full ;;
norm_tail:
    {{ normalize(tail) }}
{% for j in range((in0_d2+127)//128 // 128) %}
    INC LR4 128 ;;
{% endfor %}
    {% if ((in0_d2+127)//128) % 128 %}INC LR4 {{ ((in0_d2+127)//128) % 128 }} ;{% endif %} DEC LR5 1 ; BGT.S LR5 CR1 query ;;
    DEC LR7 1 ; BEQ LR7 CR1 done ;;
    INC LR2 {{ s0_k }} ; SET LR15 CR0 ;;
    INC LR15 128 ;;
    BLT.S LR2 LR15 head ;;
    SET LR2 CR0 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
