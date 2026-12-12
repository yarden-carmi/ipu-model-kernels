{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% set u = cr.work_qf ~ '.H' %}
{% set full = cr.lanes ~ '.L' %}
{% macro mul(scale, ds, fmt) %}MULT.VE LR0 {{ scale }} 0 LR0 {{ ds }} {{ fmt }}{% endmacro %}
{% macro rc(index, scale, ds, fmt) %}MULT.RC.VE {{ index }} {{ scale }} 0 LR0 {{ ds }} {{ fmt }}{% endmacro %}
{% macro store(act, ds, fmt, addr) %}ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ fmt }} {{ cr.work }} {{ addr }}{% endmacro %}

{% macro tile(tag, ds) %}
    {# Reduce across rows, retaining all column lanes. NX8 has no infinite codes. #}
    SET LR4 LR8 ; SET LR5 LR12 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    {{ mul('CR1',ds,qi) }} ; ACC.MAX.FIRST ; ADD LR4 LR4 LR10 ; DEC LR5 1 ;;
    BEQ LR5 CR0 {{ tag }}_max_store ;;
{{ tag }}_max:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ mul('CR1',ds,qi) }} ; ACC.MAX ; ADD LR4 LR4 LR10 ; DEC LR5 1 ; BGT.S LR5 CR1 {{ tag }}_max ;;
{{ tag }}_max_store:
    {# Keep max and its rounding residual across the exponential pass. #}
    {{ store('identity',ds,q,'LR0') }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR9 ; SET LR6 CR1 ;;
    {{ rc('LR9','CR1',ds,q) }} ; ACC.SUB ; {{ store('identity',ds,q,'LR6') }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR7 ; SET LR4 LR8 ; SET LR5 LR12 ;;
    SET LR6 CR0 ;;
    INC LR6 136 ;;
{{ tag }}_exp:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ mul(cr.log2e,ds,qi) }} ; ACC.ADD.FIRST ; ADD LR4 LR4 LR10 ; DEC LR5 1 ;;
    {{ rc('LR9',cr.log2e,ds,q) }} ; ACC.SUB ;;
    {{ rc('LR7',cr.log2e,ds,q) }} ; ACC.SUB ;;
    {{ rc('LR0','CR1',ds,u) }} ; ACC.SUB ; {{ store('exp2',ds,u,'LR6') }} ;;
    INC LR6 1 ; BGT.S LR5 CR0 {{ tag }}_exp ;;

    {# Sum exp2((x-max)*log2e - 1), without requantizing partial sums. #}
    SET LR6 CR0 ; SET LR5 LR12 ;;
    INC LR6 136 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mul('CR1',ds,u) }} ; ACC.ADD.FIRST ; INC LR6 1 ; DEC LR5 1 ; BEQ LR5 CR1 {{ tag }}_sum_store ;;
{{ tag }}_sum:
    LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mul('CR1',ds,u) }} ; ACC.ADD ; INC LR6 1 ; DEC LR5 1 ; BGT.S LR5 CR1 {{ tag }}_sum ;;
{{ tag }}_sum_store:
    SET LR6 CR0 ; SET LR4 CR0 ; SET LR13 CR1 ;;
    INC LR6 4 ; INC LR4 5 ;;
    {{ store('identity',ds,u,'LR6') }} ;;

    {# Retain the seed's four clipped ramps per octave for ln(2*sum). #}
{{ tag }}_octave:
    LD.MULT R0 LR6 {{ cr.work }} ;;
{% for j in range(8) %}
    {{ mul(cr.six,ds,u) }} ; ACC.ADD{% if j == 0 %}.FIRST{% endif %} ;;
{% endfor %}
{% for j in range(7) %}
    {{ rc('LR0',cr.six,ds,u) }} ; ACC.SUB {% if j >= 3 %}; {{ store('relu6',ds,u,'LR4') }} ;; INC LR4 1{% endif %} ;;
{% endfor %}
    BGE.S LR13 LR12 {{ tag }}_log_start ;;
    MULT.RC.VV LR2 R0 0 LR0 {{ ds }} {{ u }} ; ACC.ADD.FIRST ; {{ store('identity',ds,u,'LR6') }} ; ADD LR13 LR13 LR13 ;;
    BEQ CR0 CR0 {{ tag }}_octave ;;

{{ tag }}_log_start:
    SET LR5 CR0 ;;
    INC LR5 5 ;;
    {{ rc('LR9','CR1',ds,q) }} ; ACC.ADD.FIRST ;;
    {{ rc('LR7','CR1',ds,q) }} ; ACC.ADD ;;
{{ tag }}_log:
{% for j in range(4) %}
    LD.MULT R0 LR5 {{ cr.work }} ;;
    {{ mul(cr['w' ~ j],ds,u) }} ; ACC.ADD ; INC LR5 1 ;;
{% endfor %}
    BLT.S LR5 LR4 {{ tag }}_log ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR4 CR0 ;;
    INC LR9 128 ;;
    ADD LR7 LR9 LR9 ;;
    ADD LR2 LR7 LR9 ;;
    DEC LR4 1 ;;
{% for j in range(5) %}
    LD.LUT {{ j }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR4 2 ; INC LR5 3 ;;
    {{ mul('CR0',full,u) }} ; ACC.ADD.FIRST ; {{ store('exp2',full,u,'LR4') }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.work }} LR0 ;;
    {{ rc('LR0','CR1',full,u) }} ; ACC.SUB.FIRST ; {{ store('exp2',full,u,'LR5') }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR2 ;;
batch:
    SUB LR1 LR11 CR1 ;;
    BEQ LR1 CR0 tail ;;
full_chunk:
    {{ tile('full',full) }}
    INC LR8 1 ; INC LR3 1 ; DEC LR1 1 ;;
    BGT.S LR1 CR0 full_chunk ;;
tail:
    {{ tile('tail',cr.lanes ~ '.H') }}
    INC LR8 1 ; INC LR3 1 ; DEC LR15 1 ;;
    ADD LR8 LR8 LR14 ; BGT.S LR15 CR0 batch ;;
    HALT ;;
