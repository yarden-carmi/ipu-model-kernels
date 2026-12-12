{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% set u = cr.work_qf ~ '.H' %}
{% macro mul(src, scale, ds, fmt) %}MULT.VE {{ src }} {{ scale }} 0 LR0 {{ ds }} {{ fmt }}{% endmacro %}
{% macro tile(tag, ds) %}
    SET LR4 LR2 ; SET LR5 CR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BEQ LR11 CR1 {{ tag }}_single ;;
    ADD LR4 LR4 LR10 ;;
    {{ mul('LR0','CR1',ds,qi) }} ; ACC.MAX.FIRST ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
{{ tag }}_max:
    {{ mul('LR0','CR1',ds,qi) }} ; ACC.MAX ; INC LR5 1 ;;
    BEQ LR5 LR11 {{ tag }}_max_store ;;
    ADD LR4 LR4 LR10 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ CR0 CR0 {{ tag }}_max ;;
{{ tag }}_single:
    {{ mul('LR0','CR1',ds,qi) }} ; ACC.MAX.FIRST ;;
{{ tag }}_max_store:
    {# Keep the error of the row-scaled maximum separately. AaQ leaves R_ACC intact. #}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    SET LR6 CR1 ;;
    INC LR6 1 ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR9 ;;
    {# An extra factor of 1/2 keeps exp2 on its nonpositive domain. The log ramps undo it. #}
    {{ mul('LR0','CR0',ds,q) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ q }} {{ cr.work }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.work }} ; SET LR6 CR1 ;;
    INC LR6 1 ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ u }} {{ cr.work }} LR6 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.work }} LR0 ; SET LR4 LR2 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
    INC LR6 67 ;;
{{ tag }}_exp:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ mul('LR0',cr.log2e,ds,qi) }} ; ACC.ADD.FIRST ; ADD LR4 LR4 LR10 ;;
    {# Subtract the coarse maximum before the residual to retain the small correction. #}
    MULT.RC.VE LR9 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    {{ mul('LR9',cr.log2e,ds,q) }} ; ACC.SUB ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ q }} {{ cr.work }} LR6 ; INC LR6 1 ; INC LR5 1 ;;
    BLT.S LR5 LR11 {{ tag }}_exp ;;
    SET LR6 CR0 ; SET LR5 CR0 ;;
    INC LR6 67 ;;
    LD.MULT R0 LR6 {{ cr.work }} ; INC LR6 1 ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    BEQ LR5 LR11 {{ tag }}_sum_store ;;
    {# Merge block masses under a shared maximum. This is equivalent to
       merging block LSEs, without quantizing an intermediate log per block. #}
    SET LR2 LR15 ;;
{{ tag }}_sum_block:
    BLT.S LR2 LR11 {{ tag }}_sum_check ;;
    SET LR2 LR11 ;;
{{ tag }}_sum_check:
    BEQ LR5 LR2 {{ tag }}_next_block ;;
{{ tag }}_sum_row:
    LD.MULT R0 LR6 {{ cr.work }} ; INC LR6 1 ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.ADD ; INC LR5 1 ;;
    BLT.S LR5 LR2 {{ tag }}_sum_row ;;
{{ tag }}_next_block:
    BEQ LR5 LR11 {{ tag }}_sum_restore ;;
    ADD LR2 LR2 LR15 ; BEQ CR0 CR0 {{ tag }}_sum_block ;;
{{ tag }}_sum_restore:
    SUB LR2 LR4 LR13 ;;
{{ tag }}_sum_store:
    SET LR6 CR0 ; SET LR4 CR0 ;;
    INC LR6 3 ; INC LR4 3 ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR6 ;;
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
    {{ mul('LR9',cr.six,ds,u) }} ; ACC.SUB {% if j >= 3 %}; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ u }} {{ cr.work }} LR4 ; INC LR4 1{% endif %} ;;
{% endfor %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR6 ; BLT.S LR4 LR5 {{ tag }}_octave ;;
    SET LR4 CR0 ; LD.MULT R0 LR0 {{ cr.work }} ;;
    INC LR4 3 ;;
    {{ mul('LR0','CR1',ds,q) }} ; ACC.ADD.FIRST ;;
{{ tag }}_log:
{% for j in range(4) %}
    LD.MULT R0 LR4 {{ cr.work }} ; INC LR4 1 ;;
    {{ mul('LR0',cr['w' ~ j],ds,u) }} ; ACC.ADD {% if j == 3 %}; BLT.S LR4 LR5 {{ tag }}_log{% endif %} ;;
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
    SET LR2 LR8 ; SET LR7 CR0 ; BEQ LR12 CR0 tail ;;
full:
{{ tile('full', cr.lanes ~ '.L') }}
    INC LR2 1 ; INC LR3 1 ; INC LR7 1 ;;
    BLT.S LR7 LR12 full ;;
tail:
{{ tile('tail', cr.lanes ~ '.H') }}
    ADD LR8 LR8 LR13 ; INC LR3 1 ;;
    BLT.S LR8 LR14 batch ;;
    HALT ;;
