{% set w = cr.work %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qw = cr.work_qf ~ '.L' %}
{% set qe = cr.work_qf ~ '.H' %}
{% set full = cr.ds_pair ~ '.L' %}
{% macro tile(tag, ds) %}
    SET LR4 LR2 ; SET LR5 CR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 16 off off LR0 ; INC LR5 1 ; ADD LR4 LR4 LR10 ;;
    BEQ LR5 LR13 {{ tag }}_max_done ;;
{{ tag }}_max:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.MAX ; INC LR5 1 ; ADD LR4 LR4 LR10 ;;
    BLT.S LR5 LR13 {{ tag }}_max ;;
{{ tag }}_max_done:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ qw }} {{ w }} LR0 ;;
    LD.MULT R1 LR0 {{ w }} ; SET LR4 LR2 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 5 ;;
{{ tag }}_exp:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ qw }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ ds }} {{ qw }} {{ w }} LR7 ;;
    LD.MULT R0 LR7 {{ w }} ;;
    MULT.VE LR0 {{ cr.neg_log2e }} 0 LR0 {{ full }} {{ qw }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ qe }} {{ w }} LR6 ; ADD LR4 LR4 LR10 ; INC LR5 1 ;;
    INC LR6 1 ; BLT.S LR5 LR13 {{ tag }}_exp ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR4 5 ;;
    MULT.VE LR1 CR0 0 LR0 {{ full }} {{ qw }} ; ACC.ADD.FIRST ;;
{{ tag }}_sum_exp:
    LD.MULT R0 LR4 {{ w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qe }} ; ACC.ADD ; INC LR4 1 ; INC LR5 1 ;;
    BLT.S LR5 LR13 {{ tag }}_sum_exp ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ qw }} {{ w }} LR8 ;;
    SET LR6 CR1 ;;
    INC LR6 1 ;;
    LD.MULT R1 LR6 {{ w }} ;;

{# Interpolate log on [1, 1.5, 2] at each octave. Each clipped ramp
   contributes zero below its interval and its full increment above it. #}
    SET LR4 CR0 ; SET LR6 CR1 ; SET LR5 CR1 ;;
    INC LR4 5 ;;
{{ tag }}_log:
    LD.MULT R0 LR8 {{ w }} ;;
{% for scalar, dst in [(cr.neg12,'LR9'), (cr.neg18,'LR6')] %}
    MULT.VE LR0 {{ cr.neg12 }} 0 LR0 {{ full }} {{ qw }} ; ACC.SUB.FIRST ;;
    MULT.VE LR1 {{ scalar }} 0 LR0 {{ full }} {{ qw }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ qw }} {{ w }} {{ dst }} ;;
{% endfor %}
    MULT.VE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ qw }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qw }} {{ w }} LR8 ;;
{% for src, coef, op in [('LR9',cr.coef_a,'ACC.ADD.FIRST'), ('LR6',cr.coef_b,'ACC.ADD')] %}
    LD.MULT R0 {{ src }} {{ w }} ;;
    MULT.VE LR0 {{ coef }} 0 LR0 {{ full }} {{ qw }} ; {{ op }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ qw }} {{ w }} LR4 ; ADD LR5 LR5 LR5 ;;
    INC LR4 1 ; BLT.S LR5 LR13 {{ tag }}_log ;;
    SET LR5 CR0 ;;
    INC LR5 5 ;;
    LD.MULT R0 LR0 {{ w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qw }} ; ACC.ADD.FIRST ;;
{{ tag }}_sum_log:
    LD.MULT R0 LR5 {{ w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qw }} ; ACC.ADD ; INC LR5 1 ;;
    BLT.S LR5 LR4 {{ tag }}_sum_log ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ;;
    INC LR3 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR1 ;;
    INC LR1 128 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR8 3 ; INC LR9 4 ; SET LR15 CR0 ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ; SET LR6 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    INC LR6 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ qw }} {{ w }} LR6 ;;
batch:
    SET LR2 LR15 ;;
{% for tag, ds in [('wide', full), ('tail', cr.ds_pair ~ '.H')] %}
{% set count = columns // 128 if tag == 'wide' else (1 if columns % 128 else 0) %}
{% if count %}
{% if tag == 'wide' %}
    ADD LR15 LR15 LR14 ;;
{% endif %}
{{ tag }}_tile:
{{ tile(tag, ds) }}
{% if tag == 'wide' %}
    BLT.S LR2 LR15 wide_tile ;;
    SUB LR15 LR15 LR14 ;;
{% endif %}
{% endif %}
{% endfor %}
    ADD LR15 LR15 LR11 ; BLT.S LR3 LR12 batch ;;
    HALT ;;
