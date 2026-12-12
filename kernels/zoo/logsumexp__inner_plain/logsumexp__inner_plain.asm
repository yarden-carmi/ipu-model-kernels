{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% set u = cr.work_qf ~ '.H' %}
{% macro mul(src, scale, ds, fmt) %}MULT.VE {{ src }} {{ scale }} 0 LR0 {{ ds }} {{ fmt }}{% endmacro %}

{% macro tile(tag, ds) %}
    {# Each lane retains its column throughout the strided reduction. #}
    {# Scratch: max, ones, half, 64 ramps, then exp rows (reused for running sum). #}
    {# With a common column maximum, the outer sum of block exponent sums
       is just their combined sum. Keep that sum in the accumulator rather
       than quantizing intermediate block logsumexp values. #}
    SET LR4 CR0 ; SET LR5 CR1 ; LD.MULT R0 LR4 {{ cr.trans }} ; BEQ LR11 CR1 {{ tag }}_single ;;
    INC LR4 1 ;;
    {{ mul('LR0','CR1',ds,qi) }} ; ACC.MAX.FIRST ; LD.MULT R0 LR4 {{ cr.trans }} ;;
{{ tag }}_max:
    {{ mul('LR0','CR1',ds,qi) }} ; ACC.MAX ; INC LR5 1 ;;
    BEQ LR5 LR11 {{ tag }}_max_store ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.trans }} ; BEQ CR0 CR0 {{ tag }}_max ;;
{{ tag }}_single:
    {{ mul('LR0','CR1',ds,qi) }} ; ACC.MAX.FIRST ;;
{{ tag }}_max_store:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    SET LR6 CR1 ;;
    INC LR6 1 ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR9 ;;
    {{ mul('LR0','CR0',ds,q) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ q }} {{ cr.work }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.work }} ; SET LR6 CR1 ;;
    INC LR6 1 ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ u }} {{ cr.work }} LR6 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.work }} LR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
    INC LR6 67 ;;
{{ tag }}_block:
    SET LR7 LR2 ;;
{{ tag }}_exp:
    LD.MULT R0 LR4 {{ cr.trans }} ;;
    {{ mul('LR0',cr.log2e,ds,qi) }} ; ACC.ADD.FIRST ; INC LR4 1 ;;
    MULT.RC.VE LR9 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    {{ mul('LR9',cr.log2e,ds,q) }} ; ACC.SUB ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ q }} {{ cr.work }} LR6 ;;
    INC LR6 1 ; INC LR5 1 ; DEC LR7 1 ;;
    BEQ LR5 LR11 {{ tag }}_exp_done ;;
    BGT.S LR7 CR0 {{ tag }}_exp ;;
    BEQ CR0 CR0 {{ tag }}_block ;;
{{ tag }}_exp_done:

    SET LR6 CR0 ; SET LR5 CR0 ;;
    INC LR6 66 ;;
    LD.MULT R0 LR6 {{ cr.work }} ; INC LR6 1 ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    BEQ LR5 LR11 {{ tag }}_sum_store ;;
{{ tag }}_sum:
    LD.MULT R0 LR6 {{ cr.work }} ; INC LR6 1 ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.ADD ; INC LR5 1 ;;
    BLT.S LR5 LR11 {{ tag }}_sum ;;
{{ tag }}_sum_store:
    {# Approximate ln(2*sum) by clipped linear ramps on each octave. #}
    SET LR6 CR0 ; SET LR4 CR0 ;;
    INC LR6 67 ; INC LR4 3 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR6 ;;
    LD.MULT R1 LR1 {{ cr.work }} ;;
    {# Make an unsigned row of ones for the ramp thresholds. #}
    {{ mul('LR9','CR0',ds,q) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ u }} {{ cr.work }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.work }} ; SET LR5 CR1 ;;
    INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    SET LR5 CR0 ;;
    INC LR5 67 ;;
{{ tag }}_octave:
    LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mul('LR0','CR1',ds,u) }} ; ACC.ADD.FIRST ;;
{% for j in range(31) %}
    {{ mul('LR0','CR1',ds,u) }} ; ACC.ADD ;;
{% endfor %}
{% for j in range(16) %}
    {{ mul('LR0','CR1',ds,u) }} ; ACC.ADD ;;
{% endfor %}
{% for j in range(7) %}
{% for k in range(6) %}
    {{ mul('LR9','CR1',ds,u) }} ; ACC.SUB {% if j >= 3 and k == 5 %}; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ u }} {{ cr.work }} LR4 ;; INC LR4 1{% endif %} ;;
{% endfor %}
{% endfor %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR6 ; BLT.S LR4 LR5 {{ tag }}_octave ;;

    SET LR4 CR0 ; LD.MULT R0 LR0 {{ cr.work }} ;;
    INC LR4 2 ; DEC LR5 1 ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.ADD.FIRST ;;
{{ tag }}_log:
{% for j in range(4) %}
    LD.MULT R0 LR4 {{ cr.work }} ; INC LR4 1 ;;
    {{ mul('LR0',cr['w' ~ j],ds,u) }} ; ACC.ADD {% if j == 3 %}; BLT.S LR4 LR5 {{ tag }}_log{% endif %} ;;
{% endfor %}
    MULT.RC.VE LR9 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
{% endmacro %}

{% macro transpose(tag, ds) %}
    SET LR9 LR8 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{{ tag }}_column:
    SET LR4 LR9 ; SET LR5 CR1 ; SET LR1 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    DEC LR1 1 ;;
{{ tag }}_gather:
    MULT.EE LR6 CR1 0 LR0 {{ cr.lanes }}.L {{ qi }} ; AGG.MAX.FIRST LR1 {{ cr.lanes }}.L ; INC LR1 1 ; INC LR5 1 ; BEQ LR5 LR2 {{ tag }}_gather_last ;;
    ADD LR4 LR4 LR10 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ CR0 CR0 {{ tag }}_gather ;;
{{ tag }}_gather_last:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.trans }} LR7 ; INC LR6 1 ; SET LR1 CR0 ;;
    INC LR7 1 ;;
    BEQ LR7 LR11 {{ tag }}_transpose_done ;;
    INC LR1 128 ;;
    BLT.S LR6 LR1 {{ tag }}_column ;;
    SET LR6 CR0 ; INC LR9 1 ; BEQ CR0 CR0 {{ tag }}_column ;;
{{ tag }}_transpose_done:
    SET LR9 CR0 ; SET LR2 CR0 ;;
    INC LR9 128 ; INC LR2 64 ; SET LR1 CR1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR1 ; SET LR3 CR0 ;;
    SET LR9 CR0 ; SET LR8 CR0 ;;
    INC LR9 128 ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% for j in range(5) %}
    LD.LUT {{ j }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    SET LR13 CR0 ; BEQ LR12 CR0 tail ;;
full:
    SET LR2 CR0 ;;
    INC LR2 128 ;;
{{ transpose('full', cr.lanes ~ '.L') }}
{{ tile('full', cr.lanes ~ '.L') }}
    ADD LR8 LR8 LR14 ; INC LR3 1 ; INC LR13 1 ;;
    BLT.S LR13 LR12 full ;;
tail:
    SET LR2 LR15 ;;
{{ transpose('tail', cr.lanes ~ '.H') }}
{{ tile('tail', cr.lanes ~ '.H') }}
    HALT ;;
