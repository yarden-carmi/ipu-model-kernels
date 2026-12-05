{% set f = cr.config ~ '.L' %}
{% set w = cr.config ~ '.H' %}
{% set d = cr.lane_config ~ '.L' %}
{% set p = cr.lane_config ~ '.H' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% macro imm(r,v) %}
    SET {{ r }} CR0 ;;
    INC {{ r }} {{ v }} ;;
{% endmacro %}
{% macro lut(t) %}
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ t }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SUB LR13 LR15 CR1 ;;
    {{ imm('LR12',128) }}
    {# Slot 0 is a permanent zero guard for right shifts. The same zero
       row is the in-bounds final prefetch for the exponent passes. #}
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ cr.exps }} LR15 ;;
    LD.MULT.CYCLIC LR15 {{ cr.exps }} LR0 ;;

{# Split each packing displacement into legal cyclic window shifts. Apply the
   first shift during normalization, alongside the shifted reciprocal. #}
{% set shifts = [] %}
{% for j in range(4) %}
{% set s = namespace(a=0,b=0,c=0,cost=4) %}
{% for a in range(j*out0_d3+1) if a % 16 <= 3 or a % 16 >= 13 %}
{% for b in range(j*out0_d3-a+1) if b % 16 <= 3 or b % 16 >= 13 %}
{% set c = j*out0_d3-a-b %}
{% set cost = (1 if a else 0) + (1 if b else 0) + (1 if c else 0) %}
{% if (c % 16 <= 3 or c % 16 >= 13) and cost <= s.cost %}
{% set s.a = a %}{% set s.b = b %}{% set s.c = c %}{% set s.cost = cost %}
{% endif %}
{% endfor %}
{% endfor %}
{% set _ = shifts.append([s.a,s.b,s.c]) %}
{% endfor %}

{% macro scan(j,a,b,c) %}
    {# Keep the maximum in the input format before scaling either operand.
       Scaling before the max store can lose ties for very large logits. #}
    {{ lut(cr.lut_exp2) }}
    SET LR4 LR2 ; SET LR5 CR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BEQ LR13 CR0 max_one_{{j}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.MAX.FIRST ; ADD LR4 LR4 {{ cr.K }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR5 1 ; BEQ LR13 CR1 max_last_{{j}} ;;
max_more_{{j}}:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.MAX ; ADD LR4 LR4 {{ cr.K }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR5 1 ; BLT.S LR5 LR13 max_more_{{j}} ;;
max_last_{{j}}:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.MAX ; B max_ready_{{j}} ;;
max_one_{{j}}:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.MAX.FIRST ;;
max_ready_{{j}}:
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.tmp }} LR1 ; SET LR1 CR1 ; SET LR4 LR2 ; SET LR5 CR0 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ; DEC LR5 1 ; SET LR10 LR13 ;;
    DEC LR10 2 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR13 CR0 exp_last_{{j}} ;;
exp_more_{{j}}:
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; ADD LR4 LR4 {{ cr.K }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR12 {{ cr.log2e }} 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ d }} {{ w }} {{ cr.exps }} LR5 ; INC LR5 1 ; BLT.S LR5 LR10 exp_more_{{j}} ;;
exp_last_{{j}}:
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.VE LR12 {{ cr.log2e }} 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ d }} {{ w }} {{ cr.exps }} LR5 ; INC LR5 1 ;;

    {{ lut(cr.lut_reciprocal) }}
    LD.MULT.CYCLIC LR0 {{ cr.exps }} LR12 ; SET LR5 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ w }} ; ACC.ADD.FIRST ;;
sum_{{j}}:
    MULT.RC.VE LR12 CR1 0 LR0 {{ f }} {{ w }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.exps }} LR12 ; BLT.S LR5 LR13 sum_{{j}} ;;
    ACTIVATE.QUANTIZE reciprocal {{ d }} {{ w }} {{ cr.tmp }} LR1 ; SET LR5 CR0 ; DEC LR6 1 ;;
{% if a %}
    {{ imm('LR11',128-a) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR12 ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ f }} {{ w }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ cr.tmp }} LR1 ;;
{% else %}
    SET LR11 LR12 ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.exps }} LR12 ;;
norm_{{j}}:
    MULT.RC.VV LR11 R0 0 LR0 {{ f }} {{ w }} ; ACC.ADD.FIRST ; INC LR5 1 ; INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ cr.norm }} LR6 ; LD.MULT.CYCLIC LR5 {{ cr.exps }} LR12 ; BLT.S LR5 LR13 norm_{{j}} ;;
{% if b and c %}
    {{ imm('LR11',128-b) }}
    SUB LR7 LR6 LR13 ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR7 {{ cr.norm }} LR12 ; SUB LR8 LR7 CR1 ;;
shift_{{j}}:
    MULT.RC.VE LR11 CR1 0 LR0 {{ f }} {{ w }} ; ACC.ADD.FIRST ; INC LR7 1 ; INC LR8 1 ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ f }} {{ w }} {{ cr.norm }} LR8 ; LD.MULT.CYCLIC LR7 {{ cr.norm }} LR12 ; BLT.S LR5 LR13 shift_{{j}} ;;
{% endif %}
    INC LR2 1 ; INC LR6 1 ;;
{% endmacro %}

group:
    SET LR6 CR0 ;;
{% for j in range(4) %}
    {{ scan(j,*shifts[j]) }}
{% endfor %}
    SET LR5 CR0 ; SET LR6 LR15 ;;
    ADD LR7 LR6 LR15 ;;
    ADD LR8 LR7 LR15 ; SUB LR9 LR3 LR14 ;;
{% set idx = ['LR1','LR4','LR10','LR11'] %}
{% for j in range(4) %}
    {{ imm(idx[j],128-(shifts[j][2] or shifts[j][1])) }}
{% endfor %}
    LD.MULT.CYCLIC LR5 {{ cr.norm }} LR12 ;;
pack:
{% for j in range(4) %}
    MULT.RC.VE {{ idx[j] }} CR1 0 LR0 {{ f }} {{ w }} ; ACC.ADD{{ '.FIRST' if not j else '' }} ; INC LR{{j+5}} 1 {% if j < 3 %}; LD.MULT.CYCLIC LR{{j+6}} {{ cr.norm }} LR12 {% else %}; ADD LR9 LR9 LR14 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ p }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; LD.MULT.CYCLIC LR5 {{ cr.norm }} LR12 ; BLT.S LR5 LR15 pack {% endif %} ;;
{% endfor %}
    INC LR3 1 ; BLT.S LR2 {{ cr.K }} group ;;
    HALT ;;
