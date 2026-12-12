{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set q = cr.work_qf ~ '.L' %}
{% set u = cr.work_qf ~ '.H' %}
{% macro mul(scale, ds, fmt) %}MULT.VE LR0 {{ scale }} 0 LR0 {{ ds }} {{ fmt }}{% endmacro %}
{% macro replay(row, scale, ds) %}MULT.RC.VE {{ row }} {{ scale }} 0 LR0 {{ ds }} {{ q }}{% endmacro %}

{% macro tile(tag, ds) %}
    {# One lane per column; LR10 skips one physical reduction row. #}
    SET LR4 LR8 ; SET LR5 LR12 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ mul('CR1',ds,qi) }} ; ACC.MAX.FIRST ; ADD LR4 LR4 LR10 ; DEC LR5 1 ;;
    BEQ LR5 CR0 {{ tag }}_max_store ;;
{{ tag }}_max:
    LD.MULT R0 LR4 {{ cr.in0 }} ; DEC LR5 1 ;;
    {{ mul('CR1',ds,qi) }} ; ACC.MAX ; ADD LR4 LR4 LR10 ; BGT.S LR5 CR0 {{ tag }}_max ;;
{{ tag }}_max_store:
    {# Keep both pieces of the maximum: re-encoding a vector can change its scale. #}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    {{ replay('LR0', 'CR1', ds) }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.work }} LR9 ; SET LR4 LR8 ; SET LR5 LR12 ; SET LR6 LR14 ;;
{{ tag }}_exp:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ mul(cr.log2e,ds,qi) }} ; ACC.ADD.FIRST ; ADD LR4 LR4 LR10 ;;
    {{ replay('LR0', cr.log2e, ds) }} ; ACC.SUB ;;
    {{ replay('LR9', cr.log2e, ds) }} ; ACC.SUB ;;
    {# Bias the exp2 argument down by one; the log approximation uses 2*sum. #}
    MULT.EE LR9 CR1 0 LR0 {{ ds }} {{ u }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ u }} {{ cr.work }} LR6 ; DEC LR5 1 ;;
    INC LR6 1 ; BGT.S LR5 CR0 {{ tag }}_exp ;;

    SET LR6 LR14 ; SET LR5 LR12 ; LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mul('CR1',ds,u) }} ; ACC.ADD.FIRST ; INC LR6 1 ; DEC LR5 1 ;;
    BEQ LR5 CR0 {{ tag }}_sum_store ;;
{{ tag }}_sum:
    LD.MULT R0 LR6 {{ cr.work }} ; DEC LR5 1 ;;
    {{ mul('CR1',ds,u) }} ; ACC.ADD ; INC LR6 1 ; BGT.S LR5 CR0 {{ tag }}_sum ;;
{{ tag }}_sum_store:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR2 ;;

    {# Approximate ln(2*sum) with the inherited four clipped ramps per octave. #}
    SET LR4 CR0 ;;
    INC LR4 5 ;;
{{ tag }}_octave:
    LD.MULT R0 LR2 {{ cr.work }} ;;
    {{ mul('CR1',ds,u) }} ; ACC.ADD.FIRST ;;
{% for n in (31,16) %}
{% for j in range(n) %}
    {{ mul('CR1',ds,u) }} ; ACC.ADD ;;
{% endfor %}
{% endfor %}
{% for j in range(7) %}
{% for k in range(6) %}
    MULT.EE LR9 CR1 0 LR0 {{ ds }} {{ u }} ; ACC.SUB {% if j >= 3 and k == 5 %}; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ u }} {{ cr.work }} LR4 ;; INC LR4 1{% endif %} ;;
{% endfor %}
{% endfor %}
    {{ mul(cr.half,ds,u) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR2 ; BLT.S LR4 LR14 {{ tag }}_octave ;;

    SET LR4 CR0 ;;
    INC LR4 4 ;;
    {{ replay('LR0', 'CR1', ds) }} ; ACC.ADD.FIRST ;;
    {{ replay('LR9', 'CR1', ds) }} ; ACC.ADD ;;
{{ tag }}_log:
{% for j in range(4) %}
    LD.MULT R0 LR4 {{ cr.work }} ; INC LR4 1 ;;
    {{ mul(cr['w' ~ j],ds,u) }} ; ACC.ADD {% if j == 3 %}; BLT.S LR4 LR7 {{ tag }}_log{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR3 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR1 ; SET LR2 CR1 ;;
    SET LR9 CR0 ; SET LR8 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
    INC LR9 128 ; INC LR2 1 ; DEC LR4 1 ;;
    SET LR14 CR1 ; SET LR7 CR1 ;;
    INC LR14 8 ;;
    BGE.S LR7 LR12 batch_lut ;;
count_octaves:
    ADD LR7 LR7 LR7 ; INC LR14 4 ; BLT.S LR7 LR12 count_octaves ;;
batch_lut:
    SUB LR7 LR14 CR1 ;;
{% for j in range(5) %}
    LD.LUT {{ j }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.lanes }}.L {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.lanes }}.L {{ u }} {{ cr.work }} LR4 ;;
    LD.MULT R1 LR4 {{ cr.work }} ;;
batch:
    SUB LR13 LR11 CR1 ;;
    BEQ LR13 CR0 tail ;;
column:
{{ tile('column', cr.lanes ~ '.L') }}
    INC LR8 1 ; INC LR3 1 ; DEC LR13 1 ;;
    BGT.S LR13 CR0 column ;;
tail:
{{ tile('tail', cr.lanes ~ '.H') }}
    INC LR3 1 ; DEC LR15 1 ;;
    BEQ LR15 CR0 exit ;;
    {# Rewind to this batch's first column row, then skip its physical rows.
       The number of output tiles need not be the input row stride. #}
    SUB LR8 LR8 LR11 ; SET LR5 LR12 ;;
    INC LR8 1 ;;
batch_step:
    ADD LR8 LR8 LR10 ; DEC LR5 1 ; BGT.S LR5 CR0 batch_step ;;
    BEQ CR0 CR0 batch ;;
exit:
    HALT ;;
