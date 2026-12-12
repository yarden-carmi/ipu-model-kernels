{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% set u = cr.work_qf ~ '.H' %}
{% macro mul(src, scale, fmt) %}MULT.VE {{ src }} {{ scale }} 0 LR0 {{ cr.lanes }}.L {{ fmt }}{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR1 ; SET LR3 CR0 ;;
    SET LR9 CR0 ; SET LR8 CR0 ;;
    INC LR9 128 ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% for j in range(5) %}
    LD.LUT {{ j }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    {# Construct rows of 1 and 1/2 in working format. #}
    MULT.VE LR0 CR0 0 LR0 {{ cr.lanes }}.L {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.lanes }}.L {{ q }} {{ cr.work }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.work }} ; SET LR6 CR1 ;;
    INC LR6 1 ;;
    {{ mul('LR0','CR1',q) }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.lanes }}.L {{ u }} {{ cr.work }} LR6 ;;
    LD.MULT.CYCLIC LR1 {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR9 ;;
batch:
    SET LR13 CR0 ;;
tile:
    {# Per-column maximum over the strided reduction rows. #}
    SET LR4 LR8 ; SET LR5 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ mul('LR0','CR1',qi) }} ; ACC.MAX.FIRST ; ADD LR4 LR4 LR10 ; INC LR5 1 ;;
    BEQ LR5 LR12 max_done ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
max_loop:
    {{ mul('LR0','CR1',qi) }} ; ACC.MAX ; ADD LR4 LR4 LR10 ; INC LR5 1 ;;
    BEQ LR5 LR12 max_done ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ CR0 CR0 max_loop ;;
max_done:
    ACTIVATE.QUANTIZE identity {{ cr.lanes }}.L {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    SET LR4 LR8 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 67 ;;
exp_loop:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ mul('LR0',cr.log2e,qi) }} ; ACC.ADD.FIRST ; ADD LR4 LR4 LR10 ;;
    MULT.RC.VE LR0 {{ cr.log2e }} 0 LR0 {{ cr.lanes }}.L {{ q }} ; ACC.SUB ;;
    LD.MULT R0 LR1 {{ cr.work }} ;;
    {{ mul('LR0','CR1',q) }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ cr.lanes }}.L {{ q }} {{ cr.work }} LR6 ; INC LR5 1 ;;
    INC LR6 1 ;;
    BLT.S LR5 LR12 exp_loop ;;
    SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 67 ; LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mul('LR0','CR1',q) }} ; ACC.ADD.FIRST ; INC LR6 1 ; INC LR5 1 ;;
    BEQ LR5 LR12 sum_done ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
sum_loop:
    {{ mul('LR0','CR1',q) }} ; ACC.ADD ; INC LR6 1 ; INC LR5 1 ;;
    BEQ LR5 LR12 sum_done ;;
    LD.MULT R0 LR6 {{ cr.work }} ; BEQ CR0 CR0 sum_loop ;;
sum_done:
    SET LR6 CR0 ; SET LR4 CR0 ;;
    INC LR6 67 ; INC LR4 3 ;;
    ACTIVATE.QUANTIZE identity {{ cr.lanes }}.L {{ u }} {{ cr.work }} LR6 ;;
    {# Restore cyclic rows for the logarithm's piecewise-linear ramps. #}
    SET LR7 CR1 ;;
    INC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
    LD.MULT R1 LR1 {{ cr.work }} ;;
    SET LR5 CR0 ;;
    INC LR5 67 ;;
octave:
    LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mul('LR0','CR1',u) }} ; ACC.ADD.FIRST ;;
{% for j in range(31) %}
    {{ mul('LR0','CR1',u) }} ; ACC.ADD ;;
{% endfor %}
{% for j in range(16) %}
    {{ mul('LR0','CR1',u) }} ; ACC.ADD ;;
{% endfor %}
{% for j in range(7) %}
{% for k in range(6) %}
    {{ mul('LR9','CR1',u) }} ; ACC.SUB {% if j >= 3 and k == 5 %}; ACTIVATE.QUANTIZE relu6 {{ cr.lanes }}.L {{ u }} {{ cr.work }} LR4 ;; INC LR4 1{% endif %} ;;
{% endfor %}
{% endfor %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.lanes }}.L {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.lanes }}.L {{ u }} {{ cr.work }} LR6 ; BLT.S LR4 LR5 octave ;;
    SET LR4 CR0 ; LD.MULT R0 LR0 {{ cr.work }} ; DEC LR5 1 ;;
    INC LR4 2 ;;
    {{ mul('LR0','CR1',q) }} ; ACC.ADD.FIRST ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.work }} ;;
log_loop:
{% for j in range(4) %}
    {{ mul('LR0',cr['w' ~ j],u) }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.work }} {% if j == 3 %}; BLT.S LR4 LR5 log_loop{% endif %} ;;
{% endfor %}
    SET LR7 LR11 ;;
    DEC LR7 1 ;;
    BEQ LR13 LR7 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lanes }}.L {{ qo }} {{ cr.out0 }} LR3 ; BEQ CR0 CR0 stored ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lanes }}.H {{ qo }} {{ cr.out0 }} LR3 ;;
stored:
    INC LR8 1 ; INC LR3 1 ; INC LR13 1 ;;
    BLT.S LR13 LR11 tile ;;
    SUB LR8 LR8 LR11 ;;
    ADD LR8 LR8 LR14 ;;
    DEC LR15 1 ;;
    BGT.S LR15 CR0 batch ;;
    HALT ;;
