{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% set u = cr.work_qf ~ '.H' %}
{% set full = cr.lanes ~ '.L' %}
{% set tail = cr.lanes ~ '.H' %}
{% macro mul(src, scale, ds, fmt) %}MULT.VE {{ src }} {{ scale }} 0 LR0 {{ ds }} {{ fmt }}{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR1 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% for j in range(5) %}
    LD.LUT {{ j }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
batch:
    SET LR2 LR8 ; SET LR7 CR0 ; SET LR15 CR0 ;;
column:
    SET LR4 LR2 ; SET LR5 CR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    BEQ LR10 CR1 max_first_tail ;;
    {{ mul('LR0','CR1',full,qi) }} ; AGG.MAX.FIRST LR0 {{ full }} ; INC LR4 1 ;;
max_more:
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR5 1 ;;
    INC LR4 1 ;;
    BEQ LR5 LR10 max_tail ;;
    {{ mul('LR0','CR1',full,qi) }} ; AGG.MAX LR0 {{ full }} ; B max_more ;;
max_tail:
    {{ mul('LR0','CR1',full,qi) }} ; AGG.MAX LR0 {{ tail }} ; B max_done ;;
max_first_tail:
    {{ mul('LR0','CR1',full,qi) }} ; AGG.MAX.FIRST LR0 {{ tail }} ;;
max_done:
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    {{ mul('LR0','CR0',full,q) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.work }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.work }} ; SET LR6 CR1 ;;
    INC LR6 1 ;;
    {{ mul('LR0','CR1',full,q) }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ u }} {{ cr.work }} LR6 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.work }} LR0 ; SET LR4 LR2 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
    INC LR6 196 ;;
exp_loop:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    INC LR4 1 ;;
    {{ mul('LR0',cr.log2e,full,qi) }} ; ACC.ADD.FIRST ;;
    {{ mul('LR9',cr.log2e,full,q) }} ; ACC.SUB ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.work }} LR6 ;;
    INC LR6 1 ; INC LR5 1 ;;
    BLT.S LR5 LR10 exp_loop ;;
    SET LR6 CR0 ; SET LR5 CR1 ;;
    INC LR6 196 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    INC LR6 1 ;;
    BEQ LR10 CR1 sum_first_tail ;;
    {{ mul('LR0','CR1',full,q) }} ; AGG.SUM.FIRST LR0 {{ full }} ;;
sum_more:
    LD.MULT R0 LR6 {{ cr.work }} ; INC LR5 1 ;;
    INC LR6 1 ;;
    BEQ LR5 LR10 sum_tail ;;
    {{ mul('LR0','CR1',full,q) }} ; AGG.SUM LR0 {{ full }} ; B sum_more ;;
sum_tail:
    {{ mul('LR0','CR1',full,q) }} ; AGG.SUM LR0 {{ tail }} ; B sum_done ;;
sum_first_tail:
    {{ mul('LR0','CR1',full,q) }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
sum_done:
    SET LR6 CR0 ;;
    INC LR6 3 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ u }} {{ cr.work }} LR6 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ u }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ u }} {{ cr.work }} LR6 ;;
    LD.MULT R1 LR1 {{ cr.work }} ;;
    {{ mul('LR9','CR0',full,q) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ u }} {{ cr.work }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.work }} ; SET LR5 CR1 ;;
    INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR4 3 ; INC LR5 67 ;;
octave:
    LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mul('LR0',cr.six,full,u) }} ; ACC.ADD.FIRST ;;
{% for j in range(7) %}
    {{ mul('LR0',cr.six,full,u) }} ; ACC.ADD ;;
{% endfor %}
{% for j in range(7) %}
    {{ mul('LR9',cr.six,full,u) }} ; ACC.SUB {% if j >= 3 %}; ACTIVATE.QUANTIZE relu6 {{ full }} {{ u }} {{ cr.work }} LR4 ; INC LR4 1{% endif %} ;;
{% endfor %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ u }} {{ cr.work }} LR6 ; BLT.S LR4 LR5 octave ;;
    SET LR4 CR0 ; LD.MULT R0 LR0 {{ cr.work }} ;;
    INC LR4 3 ;;
    {{ mul('LR0','CR1',full,q) }} ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR4 {{ cr.work }} ; INC LR4 1 ;;
log_loop:
{% for j in range(4) %}
    {{ mul('LR0',cr['w' ~ j],full,u) }} ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.work }} ; INC LR4 1 {% if j == 3 %}; BLT.S LR4 LR5 log_loop{% endif %} ;;
{% endfor %}
    SET LR6 LR7 ;;
    INC LR6 68 ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.work }} LR6 ;;
    ADD LR2 LR2 LR10 ; INC LR7 1 ; INC LR15 1 ;;
    BEQ LR7 LR9 gather ;;
    BLT.S LR15 LR12 column ;;
gather:
    SET LR11 LR7 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR1 CR0 ;;
    INC LR1 68 ;;
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR1 {{ cr.work }} ;;
gather_loop:
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.RESHAPE LRD6 LRD4 7 ; LD.MULT R0 LR1 {{ cr.work }} ; INC LR1 1 ; BEQ LR11 CR1 gather_done ;;
    ADDBI LRD4 1 ; DEC LR11 1 ; B gather_loop ;;
gather_done:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; SET LR7 CR0 ; SET LR1 CR1 ;;
    BLT.S LR15 LR12 column ;;
    ADD LR8 LR8 LR13 ; DEC LR14 1 ;;
    BNZ LR14 batch ;;
    HALT ;;
