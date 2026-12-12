{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% set u = cr.work_qf ~ '.H' %}
{% set ramp_start = 3 %}
{% set exp_start = ramp_start + 64 %}
{% macro mul(src, scale, ds, fmt) %}MULT.VE {{ src }} {{ scale }} 0 LR0 {{ ds }} {{ fmt }}{% endmacro %}

{% macro tile(tag, ds) %}
    SET LR4 LR8 ; SET LR5 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    BEQ LR11 CR1 {{ tag }}_single ;;
    {{ mul('LR0','CR1',ds,qi) }} ; AGG.MAX.FIRST LR0 {{ ds }} ; INC LR4 1 ; INC LR5 1 ;;
{{ tag }}_max:
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR5 1 ;;
    BEQ LR5 LR11 {{ tag }}_max_tail ;;
    {{ mul('LR0','CR1',ds,qi) }} ; AGG.MAX LR0 {{ ds }} ; INC LR4 1 ; BEQ CR0 CR0 {{ tag }}_max ;;
{{ tag }}_max_tail:
    {{ mul('LR0','CR1',ds,qi) }} ; AGG.MAX LR0 {{ cr.lanes }}.H ; BEQ CR0 CR0 {{ tag }}_max_store ;;
{{ tag }}_single:
    {{ mul('LR0','CR1',ds,qi) }} ; AGG.MAX.FIRST LR0 {{ cr.lanes }}.H ;;
{{ tag }}_max_store:
    ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR0 ;;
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
    LD.MULT.CYCLIC LR1 {{ cr.work }} LR0 ; SET LR4 LR8 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
    INC LR6 {{ exp_start }} ;;
{{ tag }}_exp:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ mul('LR0',cr.log2e,ds,qi) }} ; ACC.ADD.FIRST ; INC LR4 1 ;;
    MULT.RC.VE LR9 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    {{ mul('LR9',cr.log2e,ds,q) }} ; ACC.SUB ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; INC LR5 1 ;;
    BEQ LR5 LR11 {{ tag }}_exp_tail ;;
    ACTIVATE.QUANTIZE exp2 {{ ds }} {{ q }} {{ cr.work }} LR6 ;;
    INC LR6 1 ; BEQ CR0 CR0 {{ tag }}_exp ;;
{{ tag }}_exp_tail:
    ACTIVATE.QUANTIZE exp2 {{ cr.lanes }}.H {{ q }} {{ cr.work }} LR6 ;;

    SET LR6 CR0 ; SET LR5 CR0 ;;
    INC LR6 {{ exp_start }} ;;
    LD.MULT R0 LR6 {{ cr.work }} ; INC LR5 1 ;;
    INC LR6 1 ; BEQ LR5 LR11 {{ tag }}_sum_single ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.ADD.FIRST ;;
{{ tag }}_sum:
    LD.MULT R0 LR6 {{ cr.work }} ; INC LR5 1 ;;
    INC LR6 1 ; BEQ LR5 LR11 {{ tag }}_sum_tail ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.ADD ; BEQ CR0 CR0 {{ tag }}_sum ;;
{{ tag }}_sum_tail:
    {{ mul('LR0','CR1',cr.lanes ~ '.H',q) }} ; ACC.ADD ; BEQ CR0 CR0 {{ tag }}_sum_store ;;
{{ tag }}_sum_single:
    {{ mul('LR0','CR1',cr.lanes ~ '.H',q) }} ; ACC.ADD.FIRST ;;
{{ tag }}_sum_store:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR6 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mul('LR0','CR1',ds,u) }} ; AGG.SUM.FIRST LR0 {{ ds }} ; ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ u }} {{ cr.work }} LR6 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ u }} ; ACC.ADD.FIRST ;;
    {# Approximate ln(2*sum) by clipped linear ramps on each octave. #}
    SET LR6 CR0 ; SET LR4 CR0 ;;
    INC LR6 {{ exp_start }} ; INC LR4 {{ ramp_start }} ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR6 ;;
    LD.MULT R1 LR1 {{ cr.work }} ;;
    {# Make an unsigned row of ones for the ramp thresholds. #}
    {{ mul('LR9','CR0',ds,q) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ u }} {{ cr.work }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.work }} ; SET LR5 CR1 ;;
    INC LR5 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    SET LR5 CR0 ;;
    INC LR5 {{ exp_start }} ;;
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
    INC LR4 {{ ramp_start - 1 }} ; DEC LR5 1 ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.ADD.FIRST ;;
{{ tag }}_log:
{% for j in range(4) %}
    LD.MULT R0 LR4 {{ cr.work }} ; INC LR4 1 ;;
    {{ mul('LR0',cr['w' ~ j],ds,u) }} ; ACC.ADD {% if j == 3 %}; BLT.S LR4 LR5 {{ tag }}_log{% endif %} ;;
{% endfor %}
    MULT.RC.VE LR9 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qo }} {{ cr.work }} LR3 ;;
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
    SET LR13 CR0 ; SET LR3 LR11 ;;
    INC LR3 68 ;;
column:
{{ tile('column', cr.lanes ~ '.L') }}
    ADD LR8 LR8 LR10 ; INC LR3 1 ; INC LR13 1 ;;
    BLT.S LR13 LR12 column ;;
    SET LR6 LR11 ; SET LR13 CR0 ; SET LR1 CR0 ;;
    INC LR6 68 ;;
gather_row:
    {# Pack row-reduction scalars for the downstream layout. #}
    SET LR7 CR0 ; LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.lanes }}.L {{ qo }} ; ACC.ADD.FIRST ;;
gather:
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.lanes }}.L {{ qo }} ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR6 1 ; INC LR13 1 ;;
    INC LR7 1 ; BEQ LR13 LR12 gather_store ;;
    BLT.S LR7 LR9 gather ;;
gather_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lanes }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; BLT.S LR13 LR12 gather_row ;;
    SET LR1 CR1 ; DEC LR15 1 ;;
    BGT.S LR15 CR0 batch ;;
    HALT ;;
