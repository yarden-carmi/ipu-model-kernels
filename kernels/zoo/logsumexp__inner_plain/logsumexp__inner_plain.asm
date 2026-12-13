{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% set u = cr.work_qf ~ '.H' %}
{% set full = cr.lanes ~ '.L' %}
{% set tail = cr.lanes ~ '.H' %}
{% macro mul(scale, fmt) %}MULT.VE LR0 {{ scale }} 0 LR0 {{ full }} {{ fmt }}{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR1 ; SET LR2 CR1 ;;
    SET LR9 CR0 ; SET LR8 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; INC LR9 128 ; INC LR2 1 ;;
    DEC LR4 1 ; SET LR14 CR1 ; SET LR7 CR1 ;;
    INC LR14 8 ; BGE.S LR7 LR12 lut ;;
count_octaves:
    ADD LR7 LR7 LR7 ; INC LR14 4 ; BLT.S LR7 LR12 count_octaves ;;
lut:
    SUB LR7 LR14 CR1 ;;
{% for j in range(5) %}
    LD.LUT {{ j }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ u }} {{ cr.work }} LR4 ;;
    LD.MULT R1 LR4 {{ cr.work }} ; INC LR1 128 ;;
tile:
    SET LR13 CR0 ;;
row:
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    SET LR4 LR8 ; SET LR5 LR10 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    BEQ LR5 CR1 max_first_tail ;;
    {{ mul('CR1',qi) }} ; AGG.MAX.FIRST LR0 {{ full }} ; INC LR4 1 ; DEC LR5 1 ;;
max_more:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR5 CR1 max_tail ;;
    {{ mul('CR1',qi) }} ; AGG.MAX LR0 {{ full }} ; INC LR4 1 ; DEC LR5 1 ; B max_more ;;
max_tail:
    {{ mul('CR1',qi) }} ; AGG.MAX LR0 {{ tail }} ; B max_done ;;
max_first_tail:
    {{ mul('CR1',qi) }} ; AGG.MAX.FIRST LR0 {{ tail }} ;;
max_done:
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ u }} ; AGG.MAX.FIRST LR1 {{ full }} ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.work }} LR13 ;;
    LD.MULT R1 LR13 {{ cr.work }} ; SET LR4 LR8 ; SET LR5 LR10 ; SET LR6 LR9 ;;
    INC LR6 128 ;;
exp_loop:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ mul(cr.log2e,qi) }} ; ACC.ADD.FIRST ; INC LR4 1 ;;
    MULT.EE LR9 {{ cr.log2e }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ u }} {{ cr.work }} LR6 ; DEC LR5 1 ;;
    INC LR6 1 ; BGT.S LR5 CR0 exp_loop ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    SET LR6 LR9 ; SET LR5 LR10 ;;
    INC LR6 128 ; LD.MULT R0 LR6 {{ cr.work }} ;;
    BEQ LR5 CR1 sum_first_tail ;;
    {{ mul('CR1',u) }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR6 1 ; DEC LR5 1 ;;
sum_more:
    LD.MULT R0 LR6 {{ cr.work }} ; BEQ LR5 CR1 sum_tail ;;
    {{ mul('CR1',u) }} ; AGG.SUM LR0 {{ full }} ; INC LR6 1 ; DEC LR5 1 ; B sum_more ;;
sum_tail:
    {{ mul('CR1',u) }} ; AGG.SUM LR0 {{ tail }} ; B sum_done ;;
sum_first_tail:
    {{ mul('CR1',u) }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
sum_done:
    ADD LR6 LR13 LR9 ; ACTIVATE.QUANTIZE identity {{ full }} {{ u }} {{ cr.work }} LR6 ;;
    ADD LR8 LR8 LR10 ; INC LR13 1 ; DEC LR11 1 ;;
    BEQ LR11 CR0 gather ;;
    BLT.S LR13 LR9 row ;;
gather:
    {# The writer's inner-lane layout requires packing scalar row reductions. #}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    SET LR4 CR0 ; SUB LR5 LR13 CR1 ;;
gather_max:
    LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.MAX.FIRST LR4 {{ full }} ;;
    INC LR4 1 ; BLT.S LR4 LR5 gather_max ;;
    SET LR6 LR9 ;;
    INC LR6 128 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.work }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR0 ; SET LR4 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
gather_sum:
    ADD LR6 LR4 LR9 ; LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ u }} ; AGG.MAX.FIRST LR4 {{ full }} ;;
    INC LR4 1 ; BLT.S LR4 LR5 gather_sum ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ u }} {{ cr.work }} LR2 ;;
    SET LR4 CR0 ;;
    INC LR4 5 ;;
octave:
    LD.MULT R0 LR2 {{ cr.work }} ;;
    {{ mul('CR1',u) }} ; ACC.ADD.FIRST ;;
{% for n in (31,16) %}
{% for j in range(n) %}
    {{ mul('CR1',u) }} ; ACC.ADD ;;
{% endfor %}
{% endfor %}
{% for j in range(7) %}
{% for k in range(6) %}
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB {% if j >= 3 and k == 5 %}; ACTIVATE.QUANTIZE relu6 {{ full }} {{ u }} {{ cr.work }} LR4 ;; INC LR4 1{% endif %} ;;
{% endfor %}
{% endfor %}
    {{ mul(cr.half,u) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ u }} {{ cr.work }} LR2 ; BLT.S LR4 LR14 octave ;;
    SET LR4 CR0 ;;
    INC LR4 4 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
log:
{% for j in range(4) %}
    LD.MULT R0 LR4 {{ cr.work }} ; INC LR4 1 ;;
    {{ mul(cr['w' ~ j],u) }} ; ACC.ADD {% if j == 3 %}; BLT.S LR4 LR7 log{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    BGT.S LR11 CR0 tile ;;
    HALT ;;
