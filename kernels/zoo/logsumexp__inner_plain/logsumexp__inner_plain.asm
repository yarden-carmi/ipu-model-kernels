{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set u = cr.full ~ '.H' %}
{% set diff = cr.tail ~ '.H' %}
{% set full = cr.full ~ '.L' %}
{% set weights = [cr.w0, cr.w1, cr.w2, cr.w3] %}
{% macro set_small(reg, n) %}
    SET {{ reg }} CR0 ;;
    INC {{ reg }} {{ n }} ;;
{% endmacro %}
{% macro tile(tag, ds) %}
    # Pass 1: lane-wise maximum. Preserve a residual when spilling it.
    SET LR2 LR1 ; SET LR3 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    ADD LR2 LR2 LR13 ; MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.MAX.FIRST ; BEQ LR3 LR12 {{ tag }}_max_done ;;
{{ tag }}_max:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.MAX ; ADD LR2 LR2 LR13 ; BLT.S LR3 LR12 {{ tag }}_max ;;
{{ tag }}_max_done:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.work }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.work }} LR8 ; SET LR2 LR1 ; SET LR3 CR0 ;;
{{ set_small('LR4', 8) }}
    # Pass 2: exp(x-m) per row, including the unit term at the peak.
{{ tag }}_exp:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; ADD LR2 LR2 LR13 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.SUB ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ ds }} {{ diff }} {{ cr.work }} LR9 ;;
    LD.MULT R0 LR9 {{ cr.work }} ; INC LR3 1 ;;
    MULT.VE LR0 {{ cr.neg_log2e }} 0 LR0 {{ ds }} {{ diff }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ u }} {{ cr.work }} LR4 ;;
    INC LR4 1 ; BLT.S LR3 LR12 {{ tag }}_exp ;;

{{ set_small('LR4', 8) }}
    SET LR3 CR0 ; MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ diff }} ; ACC.ADD.FIRST ;;
{{ tag }}_sum:
    LD.MULT R0 LR4 {{ cr.work }} ; INC LR3 1 ;;
    MULT.VE LR0 {{ cr.scale_sum }} 0 LR0 {{ ds }} {{ u }} ; ACC.ADD ; INC LR4 1 ; BLT.S LR3 LR12 {{ tag }}_sum ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR11 ;;
    LD.MULT R1 LR10 {{ cr.work }} ; SET LR5 LR7 ;;
{{ set_small('LR4', 8) }}
    # log(s) on [1, rows]: sum weighted clipped ramps. Each octave
    # has four linear segments, with knots 1, 5/4, 3/2, 7/4, 2.
{{ tag }}_ramps:
    LD.MULT R0 LR11 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.half }} 0 LR0 {{ ds }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ u }} {{ cr.work }} LR11 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ u }} ; ACC.ADD.FIRST ;;
{% for i in range(7) %}
    MULT.VE LR8 {{ cr.step }} 0 LR0 {{ ds }} {{ u }} ; ACC.SUB {% if i >= 3 %}; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ u }} {{ cr.work }} LR4 {% endif %};;
{% if i >= 3 %}    INC LR4 1 ;;{% endif %}
{% endfor %}
    DEC LR5 1 ;;
    BNE LR5 CR0 {{ tag }}_ramps ;;
{{ set_small('LR4', 8) }}
    SET LR5 LR7 ; MULT.VE LR8 CR0 0 LR0 {{ ds }} {{ u }} ; ACC.ADD.FIRST ;;
{{ tag }}_log:
{% for w in weights %}
    LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.VE LR0 {{ w }} 0 LR0 {{ ds }} {{ u }} ; ACC.ADD ; INC LR4 1 ;;
{% endfor %}
    DEC LR5 1 ;;
    BNE LR5 CR0 {{ tag }}_log ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} CR0 LR14 ;;
    INC LR14 1 ;;
{% endmacro %}

{% set n = namespace(octaves=1) %}
{% for k in range(1, 31) %}
{% if rows > 2 ** k %}{% set n.octaves = k + 1 %}{% endif %}
{% endfor %}
    SET LR0 CR0 ;;
{{ set_small('LR8', 128) }}
    SET LR1 CR0 ;;
{{ set_small('LR9', 2) }}
{{ set_small('LR10', 3) }}
{{ set_small('LR11', 4) }}
{{ set_small('LR7', n.octaves) }}
{% for i in range(5) %}
    LD.LUT {{ i }} CR0 LR15 ;;
    INC LR15 1 ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ u }} {{ cr.work }} LR10 ;;
    SET LR15 LR14 ;;
    INC LR15 {{ out0_d0 * ((cols + 127) // 128) }} ;;
batch:
    SET LR6 CR1 ; BEQ LR13 CR1 tail_tile ;;
full_tile:
{{ tile('full', full) }}
    INC LR1 1 ; INC LR6 1 ;;
    BLT.S LR6 LR13 full_tile ;;
tail_tile:
{{ tile('tail', cr.tail ~ '.L') }}
    # LR2 has advanced by rows * tiles in the exponential pass.
    DEC LR6 1 ;;
    SUB LR1 LR2 LR6 ;;
    BNE LR14 LR15 batch ;;
    HALT ;;
