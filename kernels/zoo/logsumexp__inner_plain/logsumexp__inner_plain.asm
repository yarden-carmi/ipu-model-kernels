{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% set u = cr.work_qf ~ '.H' %}
{% macro mul(scale, fmt, ds) %}MULT.VE LR0 {{ scale }} 0 LR0 {{ ds }} {{ fmt }}{% endmacro %}

{% macro tile(tag, ds, last) %}
    {# Each accumulator lane follows one column through the reduction. #}
    SET LR4 LR8 ; SET LR5 LR12 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ mul('CR1',qi,ds) }} ; ACC.MAX.FIRST ; ADD LR4 LR4 LR10 ; DEC LR5 1 ;;
    BEQ LR5 CR0 {{ tag }}_max_done ;;
{{ tag }}_max:
    LD.MULT R0 LR4 {{ cr.in0 }} ; DEC LR5 1 ;;
    {{ mul('CR1',qi,ds) }} ; ACC.MAX ; ADD LR4 LR4 LR10 ; BGT.S LR5 CR0 {{ tag }}_max ;;
{{ tag }}_max_done:
    {# Retain a residual so max quantization does not perturb the shift. #}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.work }} LR9 ; SET LR4 LR8 ; SET LR5 LR12 ; SET LR6 LR14 ;;
{{ tag }}_exp:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ mul(cr.log2e,qi,ds) }} ; ACC.ADD.FIRST ; ADD LR4 LR4 LR10 ;;
    MULT.RC.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VE LR9 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE exp2 {{ ds }} {{ u }} {{ cr.work }} LR6 ; DEC LR5 1 ;;
    INC LR6 1 ; BGT.S LR5 CR0 {{ tag }}_exp ;;
{% if last %}
    SUB LR8 LR4 LR10 ;; INC LR8 1 ;;
{% else %}
    INC LR8 1 ;;
{% endif %}
    SET LR6 LR14 ; SET LR5 LR12 ; LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mul('CR1',u,ds) }} ; ACC.ADD.FIRST ; INC LR6 1 ; DEC LR5 1 ;;
    BEQ LR5 CR0 {{ tag }}_sum_done ;;
{{ tag }}_sum:
    LD.MULT R0 LR6 {{ cr.work }} ; DEC LR5 1 ;;
    {{ mul('CR1',u,ds) }} ; ACC.ADD ; INC LR6 1 ; BGT.S LR5 CR0 {{ tag }}_sum ;;
{{ tag }}_sum_done:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR2 ;;

    {# Inherited clipped ramps for ln(2*sum), four per octave.
       The first four are saturated since the shifted sum is at least one;
       omit them from the readback to remove the ln(2) offset. #}
    SET LR4 CR0 ;; INC LR4 5 ;;
{{ tag }}_octave:
    LD.MULT R0 LR2 {{ cr.work }} ;;
    {{ mul('CR1',u,ds) }} ; ACC.ADD.FIRST ;;
{% for n in (31,16) %}
{% for j in range(n) %}
    {{ mul('CR1',u,ds) }} ; ACC.ADD ;;
{% endfor %}
{% endfor %}
{% for j in range(7) %}
{% for k in range(6) %}
    MULT.EE LR11 CR1 0 LR0 {{ ds }} {{ u }} ; ACC.SUB {% if j >= 3 and k == 5 %}; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ u }} {{ cr.work }} LR4 ;; INC LR4 1{% endif %} ;;
{% endfor %}
{% endfor %}
    {{ mul(cr.half,u,ds) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR2 ; BLT.S LR4 LR14 {{ tag }}_octave ;;
    SET LR4 CR0 ;; INC LR4 8 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; BGE.S LR4 LR7 {{ tag }}_store ;;
{{ tag }}_log:
{% for j in range(4) %}
    LD.MULT R0 LR4 {{ cr.work }} ; INC LR4 1 ;;
    {{ mul(cr['w' ~ j],u,ds) }} ; ACC.ADD {% if j == 3 %}; BLT.S LR4 LR7 {{ tag }}_log{% endif %} ;;
{% endfor %}
{{ tag }}_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR1 ; SET LR2 CR1 ;;
    SET LR9 CR0 ; SET LR8 CR0 ; SET LR3 CR0 ;;
    INC LR9 128 ; INC LR2 1 ;;
    SET LR11 LR9 ; SET LR4 CR0 ;;
    SET LR14 CR1 ; SET LR7 CR1 ; DEC LR4 1 ;;
    INC LR14 8 ; BGE.S LR7 LR12 lut ;;
count_octaves:
    ADD LR7 LR7 LR7 ; INC LR14 4 ;;
    BLT.S LR7 LR12 count_octaves ;;
lut:
    SUB LR7 LR14 CR1 ;;
{% for j in range(5) %}
    LD.LUT {{ j }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.lanes }}.L {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.lanes }}.L {{ u }} {{ cr.work }} LR4 ;;
    LD.MULT R1 LR4 {{ cr.work }} ;;
batch:
    SUB LR13 LR10 CR1 ;;
    BEQ LR13 CR0 tail ;;
column:
    {{ tile('column', cr.lanes ~ '.L', false) }}
    DEC LR13 1 ;;
    BGT.S LR13 CR0 column ;;
tail:
    {{ tile('tail', cr.lanes ~ '.H', true) }}
    DEC LR15 1 ;;
    BGT.S LR15 CR0 batch ;;
    HALT ;;
