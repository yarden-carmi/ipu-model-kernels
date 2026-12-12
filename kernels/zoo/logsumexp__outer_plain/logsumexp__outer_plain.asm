{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% set u = cr.work_qf ~ '.H' %}
{% macro mul(src, scale, ds, fmt) %}MULT.VE {{ src }} {{ scale }} 0 LR0 {{ ds }} {{ fmt }}{% endmacro %}

{% macro tile(tag, ds) %}
    {# Each lane retains its column throughout the strided reduction. #}
    {# Scratch: max, ones, half, 64 ramps, then exp rows (reused for running sum). #}
    SET LR4 LR8 ; SET LR5 CR0 ;;
{{ tag }}_max_column:
    SET LR6 LR4 ; SET LR7 CR1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    BEQ LR10 CR1 {{ tag }}_max_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.lanes }}.L {{ qi }} ; AGG.MAX.FIRST LR5 {{ cr.lanes }}.L ; INC LR6 1 ;;
{{ tag }}_max_chunk:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    BEQ LR7 LR10 {{ tag }}_max_last ;;
    INC LR7 1 ; BEQ LR7 LR10 {{ tag }}_max_last ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.lanes }}.L {{ qi }} ; AGG.MAX LR5 {{ cr.lanes }}.L ; INC LR6 1 ; BEQ CR0 CR0 {{ tag }}_max_chunk ;;
{{ tag }}_max_single:
    MULT.VE LR0 CR1 0 LR0 {{ cr.lanes }}.L {{ qi }} ; AGG.MAX.FIRST LR5 {{ cr.lanes }}.H ; BEQ CR0 CR0 {{ tag }}_max_next ;;
{{ tag }}_max_last:
    MULT.VE LR0 CR1 0 LR0 {{ cr.lanes }}.L {{ qi }} ; AGG.MAX LR5 {{ cr.lanes }}.H ;;
{{ tag }}_max_next:
    ADD LR4 LR4 LR10 ; INC LR5 1 ;;
    BLT.S LR5 {% if tag == 'full' %}LR9{% else %}LR2{% endif %} {{ tag }}_max_column ;;
{{ tag }}_max_store:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    SET LR6 CR1 ;;
    INC LR6 1 ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR9 ;;
    {{ mul('LR0','CR0',cr.lanes ~ '.L',q) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.lanes }}.L {{ q }} {{ cr.work }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.work }} ; SET LR6 CR1 ;;
    INC LR6 1 ;;
    {{ mul('LR0','CR1',cr.lanes ~ '.L',q) }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.lanes }}.L {{ u }} {{ cr.work }} LR6 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.work }} LR0 ; SET LR4 LR8 ; SET LR5 CR0 ;;
{{ tag }}_exp_column:
    SET LR9 LR5 ; SET LR7 LR4 ;;
    INC LR9 128 ; SET LR6 CR0 ; SET LR1 CR0 ;;
    INC LR6 195 ;;
{{ tag }}_exp:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    {{ mul('LR0',cr.log2e,cr.lanes ~ '.L',qi) }} ; ACC.ADD.FIRST ; INC LR7 1 ;;
    MULT.EE LR9 {{ cr.log2e }} 0 LR0 {{ cr.lanes }}.L {{ q }} ; ACC.SUB ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.lanes }}.L {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ cr.lanes }}.L {{ q }} {{ cr.work }} LR6 ;;
    INC LR6 1 ; INC LR1 1 ;;
    BLT.S LR1 LR10 {{ tag }}_exp ;;
    SET LR6 CR0 ; SET LR1 CR1 ;;
    INC LR6 195 ; LD.MULT R0 LR6 {{ cr.work }} ;;
    BEQ LR10 CR1 {{ tag }}_sum_single ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.lanes }}.L {{ q }} ; AGG.SUM.FIRST LR0 {{ cr.lanes }}.L ; INC LR6 1 ;;
{{ tag }}_sum:
    LD.MULT R0 LR6 {{ cr.work }} ; INC LR1 1 ;;
    BEQ LR1 LR10 {{ tag }}_sum_last ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.lanes }}.L {{ q }} ; AGG.SUM LR0 {{ cr.lanes }}.L ; INC LR6 1 ; BEQ CR0 CR0 {{ tag }}_sum ;;
{{ tag }}_sum_single:
    MULT.VE LR0 CR1 0 LR0 {{ cr.lanes }}.L {{ q }} ; AGG.SUM.FIRST LR0 {{ cr.lanes }}.H ; BEQ CR0 CR0 {{ tag }}_sum_column_store ;;
{{ tag }}_sum_last:
    MULT.VE LR0 CR1 0 LR0 {{ cr.lanes }}.L {{ q }} ; AGG.SUM LR0 {{ cr.lanes }}.H ;;
{{ tag }}_sum_column_store:
    SET LR6 LR5 ;;
    INC LR6 67 ; ACTIVATE.QUANTIZE identity {{ cr.out_tail }}.H {{ u }} {{ cr.work }} LR6 ;;
    ADD LR4 LR4 LR10 ; INC LR5 1 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
    BLT.S LR5 {% if tag == 'full' %}LR9{% else %}LR2{% endif %} {{ tag }}_exp_column ;;
    SET LR5 CR0 ;;
{{ tag }}_gather_sum:
    SET LR6 LR5 ;;
    INC LR6 67 ; LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.lanes }}.L {{ u }} ; AGG.SUM.FIRST LR5 {{ cr.out_tail }}.H ;;
    INC LR5 1 ;;
    BLT.S LR5 {% if tag == 'full' %}LR9{% else %}LR2{% endif %} {{ tag }}_gather_sum ;;
    SET LR9 CR0 ; SET LR1 CR1 ;;
    INC LR9 128 ;;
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
    {{ mul('LR0',cr.six,ds,u) }} ; ACC.ADD.FIRST ;;
{% for j in range(7) %}
    {{ mul('LR0',cr.six,ds,u) }} ; ACC.ADD ;;
{% endfor %}
{% for j in range(7) %}
    {{ mul('LR9',cr.six,ds,u) }} ; ACC.SUB {% if j >= 3 %}; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ u }} {{ cr.work }} LR4 ;; INC LR4 1{% endif %} ;;
{% endfor %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR6 ; BLT.S LR4 LR5 {{ tag }}_octave ;;

    SET LR4 CR0 ; LD.MULT R0 LR0 {{ cr.work }} ;;
    INC LR4 2 ; DEC LR5 1 ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.ADD.FIRST ;;
{{ tag }}_log:
{% for j in range(4) %}
    LD.MULT R0 LR4 {{ cr.work }} ; INC LR4 1 ;;
    {{ mul('LR0',cr['w' ~ [j, 2] | min],ds,u) }} ; ACC.ADD {% if j == 3 %}; BLT.S LR4 LR5 {{ tag }}_log{% endif %} ;;
{% endfor %}
    MULT.RC.VE LR9 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR1 ; SET LR3 CR0 ;;
    SET LR9 CR0 ; SET LR8 CR0 ;;
    INC LR9 128 ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
{% for j in range(5) %}
    LD.LUT {{ j }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
batch:
    SET LR13 CR0 ; BEQ LR12 CR0 tail ;;
full:
{{ tile('full', cr.lanes ~ '.L') }}
    SET LR4 LR10 ;;
{% for j in range(7) %}
    ADD LR4 LR4 LR4 ;;
{% endfor %}
    ADD LR8 LR8 LR4 ; INC LR3 1 ; INC LR13 1 ;;
    BLT.S LR13 LR12 full ;;
tail:
{{ tile('tail', cr.out_tail ~ '.L') }}
    ADD LR8 LR8 LR14 ; INC LR3 1 ; DEC LR15 1 ;;
    BGT.S LR15 CR0 batch ;;
    HALT ;;
