{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% set u = cr.work_qf ~ '.H' %}
{% macro tile(tag, ds) %}
    {# The seed's max/exp/sum passes now keep one column in each lane. #}
    SET LR4 LR8 ; SET LR5 CR1 ; LD.MULT R0 LR8 {{ cr.in0 }} ; BEQ LR11 CR1 {{ tag }}_single ;;
    ADD LR4 LR4 LR10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.MAX.FIRST ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
{{ tag }}_max:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.MAX ; INC LR5 1 ;;
    BEQ LR5 LR11 {{ tag }}_max_done ;;
    ADD LR4 LR4 LR10 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ CR0 CR0 {{ tag }}_max ;;
{{ tag }}_single:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.MAX.FIRST ;;
{{ tag }}_max_done:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.work }} ; SET LR4 LR8 ; SET LR5 CR0 ; SET LR6 LR7 ;;
{{ tag }}_exp:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; ADD LR4 LR4 LR10 ;;
    MULT.VE LR9 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ u }} {{ cr.work }} LR6 ;;
    INC LR6 1 ; BLT.S LR5 LR11 {{ tag }}_exp ;;

    SET LR5 CR1 ; SET LR6 LR7 ; LD.MULT R0 LR7 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ u }} ; ACC.ADD.FIRST ; INC LR6 1 ;;
    BEQ LR5 LR11 {{ tag }}_sum_done ;;
{{ tag }}_sum:
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ u }} ; ACC.ADD ; INC LR5 1 ; INC LR6 1 ;;
    BLT.S LR5 LR11 {{ tag }}_sum ;;
{{ tag }}_sum_done:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR1 ;;

    {# Four clipped ramps per octave interpolate ln(sum) on [1, 2]. #}
    SET LR4 CR0 ; LD.MULT R1 LR2 {{ cr.work }} ;;
    INC LR4 3 ;;
{{ tag }}_octave:
    LD.MULT R0 LR1 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.six }} 0 LR0 {{ ds }} {{ u }} ; ACC.ADD.FIRST ;;
{% for j in range(3) %}
    MULT.VE LR0 {{ cr.six }} 0 LR0 {{ ds }} {{ u }} ; ACC.ADD ;;
{% endfor %}
{% for j in range(7) %}
    MULT.VE LR9 {{ cr.six }} 0 LR0 {{ ds }} {{ u }} ; ACC.SUB {% if j >= 3 %}; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ u }} {{ cr.work }} LR4 ;; INC LR4 1{% endif %} ;;
{% endfor %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR1 ; BLT.S LR4 LR7 {{ tag }}_octave ;;

    SET LR4 CR0 ; LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR4 3 ;;
{{ tag }}_log:
{% for j in range(4) %}
    LD.MULT R0 LR4 {{ cr.work }} ;;
    INC LR4 1 ;;
    MULT.VE LR0 {{ cr['w' ~ j] }} 0 LR0 {{ ds }} {{ u }} ; ACC.ADD {% if j == 3 %}; BLT.S LR4 LR7 {{ tag }}_log{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR1 ; SET LR2 CR1 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR7 CR0 ; SET LR4 CR0 ; INC LR2 1 ;;
    INC LR9 128 ; INC LR7 67 ; DEC LR4 1 ;;
{% for j in range(5) %}
    LD.LUT {{ j }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    MULT.VE LR0 CR0 0 LR0 {{ cr.lanes }}.L {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.lanes }}.L {{ u }} {{ cr.work }} LR2 ;;
    LD.MULT R1 LR2 {{ cr.work }} ;;
    MULT.VE LR9 CR1 0 LR0 {{ cr.lanes }}.L {{ u }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.lanes }}.L {{ u }} {{ cr.work }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
batch:
    SET LR13 CR0 ; BEQ LR12 CR0 tail ;;
full:
{{ tile('full', cr.lanes ~ '.L') }}
    INC LR8 1 ; INC LR3 1 ; INC LR13 1 ;;
    BLT.S LR13 LR12 full ;;
tail:
{{ tile('tail', cr.lanes ~ '.H') }}
    ADD LR8 LR8 LR14 ; INC LR3 1 ; DEC LR15 1 ;;
    BGT.S LR15 CR0 batch ;;
    HALT ;;
