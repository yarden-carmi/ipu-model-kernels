{% set ds = cr.ds_pair ~ '.L' %}
{% set tail = cr.ds_pair ~ '.H' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set needed = (out0_d2 * stride + 127) // 128 %}
{% set ic = (in0_d2 + 127) // 128 %}
{% set ni = cin // groups %}
{% set taps = kh * kw %}
{% set block = (ni + 13) // 14 %}
{% set samples = 32 if stride == 1 and out0_d2 >= 128 else 128 %}

{# LR8 is the current input channel's center-chunk base. #}
{% macro column(x) %}
    {% if x < padding %}BLT.S LR5 CR0 skip_{{x}} ;;{% endif %}
    {% if x == kw - 1 and padding %}BGE.S LR5 {{cr.widths}}.L skip_{{x}} ;;{% endif %}
    {% if x == 0 %}SET LR14 LR5 ;;{% else %}SET LR14 LR5 ;; INC LR14 {{x}} ;;{% endif %}
    {% if ic > 1 %}
    {% for j in range(ic - 1) %}ADD LR14 LR14 LR5 ;;{% endfor %}
    {% if x %}INC LR14 {{x * (ic - 1)}} ;;{% endif %}
    {% endif %}
    ADD LR14 LR14 LR8 ; LD.MULT.CYCLIC LR14 {{cr.in0}} LR0 ;;
    {% if padding %}
    {% if ic > 1 %}
    BEQ LR6 CR0 top_{{x}} ;;
    ADD LR13 LR12 LR12 ; DEC LR14 1 ;;
    ADD LR13 LR13 LR12 ; LD.MULT.CYCLIC LR14 {{cr.in0}} LR13 ;;
    INC LR14 1 ; B top_ready_{{x}} ;;
top_{{x}}:
    ADD LR13 LR12 LR12 ; SET LR15 LR0 ;;
    ADD LR13 LR13 LR12 ; INC LR15 4 ; LD.MULT.CYCLIC LR15 {{cr.weights}} LR13 ;;
top_ready_{{x}}:
    {% endif %}
    {% endif %}
    {% if ic > 1 %}
    SET LR15 LR6 ;;
    INC LR15 1 ;;
    BGE.S LR15 {{cr.chunks}}.L bottom_{{x}} ;;
    INC LR14 1 ; LD.MULT.CYCLIC LR14 {{cr.in0}} LR12 ; B bottom_ready_{{x}} ;;
bottom_{{x}}:
    SET LR15 LR0 ;;
    INC LR15 4 ; LD.MULT.CYCLIC LR15 {{cr.weights}} LR12 ;;
bottom_ready_{{x}}:
    {% endif %}
    {% for y in range(kh) %}
    {% set shift = y - padding %}
    {% if loop.first and shift < 0 %}SET LR13 LR0 ;;{% endif %}
    MULT.RC.VE {{'LR13' if shift else 'LR0'}} LR10 {{y + 1}} LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1
    {% if shift < 0 %}; DEC LR13 {{0 - shift}}{% elif shift > 0 %}; INC LR13 1{% endif %} ;;
    {% if shift == 0 %}SET LR13 LR0 ;;{% endif %}
    {% endfor %}
    {% if padding %}B next_{{x}} ;;
skip_{{x}}:
    INC LR10 {{kh}} ;;
next_{{x}}:
    {% endif %}
{% endmacro %}

{% macro store(ds_out) %}
    ACTIVATE.QUANTIZE identity {{ds_out}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

{% macro signed_zero() %}
    SET LR14 CR0 ; ADD LR13 LR12 LR12 ;;
    INC LR14 5 ; LD.MULT.CYCLIC LR14 {{cr.weights}} LR13 ;;
    DEC LR14 2 ; LD.MULT R0 LR14 {{cr.weights}} ;;
    MULT.RC.VE LR13 LR0 4 LR0 {{ds}} {{q}} ; ACC.ADD ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ; INC LR2 {{6 + 2 * needed}} ; SET LR15 CR0 ;;
    DEC LR15 1 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
    LD.MULT R0 LR0 {{cr.weights}} ; SET LR14 CR0 ;;
    INC LR14 {{samples + 3}} ; MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE generic {{ds}} {{q}} {{cr.samples}} LR14 ;;
    {% if ic == 1 %}
    ADD LR13 LR12 LR12 ;;
    ADD LR13 LR13 LR12 ; LD.MULT.CYCLIC LR15 {{cr.weights}} LR13 ;;
    LD.MULT.CYCLIC LR15 {{cr.weights}} LR12 ;;
    {% endif %}
channel_out:
    SET LR5 CR0 ;;
    {% if padding %}DEC LR5 {{padding}} ;;{% endif %}
output_column:
    SET LR6 CR0 ; SET LR7 CR0 ;;
input_chunk:
    ADD LR14 LR6 LR6 ; SET LR15 LR12 ;;
    INC LR14 6 ; INC LR15 152 ;;
    BEQ LR15 {{cr.qf_in0}}.L mask_ready ;;
    INC LR14 1 ;;
mask_ready:
    LD.MASK LR14 {{cr.weights}} ;;
    SET LR11 LR2 ; MULT.EE LR0 CR0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ;;
digit_pass:
    SET LR9 CR0 ; ADD LR8 LR3 LR6 ; LD.MULT R0 LR11 {{cr.weights}} ;;
    SET LR10 CR0 ;;
    MULT.EE LR10 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 126 ; B weight_ready ;;
{% if ni > 14 %}
weight_row:
    INC LR11 1 ; LD.MULT R0 LR11 {{cr.weights}} ;;
{% endif %}
weight_ready:
    SET LR10 CR0 ;;
    DEC LR10 1 ;;
channel_in:
    {% for x in range(kw) %}{{ column(x) }}{% endfor %}
    {% if ni > 1 %}
    INC LR9 1 ; ADD LR8 LR8 {{cr.plane}} ;;
    BGE.S LR9 {{cr.channels}}.L digit_end ;;
    {% if ni > 14 %}
    SET LR15 CR0 ;;
    INC LR15 {{14 * taps - 1}} ;;
    BGE.S LR10 LR15 weight_row ;;
    {% endif %}
    B channel_in ;;
    {% endif %}
{% if ni > 1 %}digit_end:{% endif %}
    SET LR15 LR2 ; INC LR11 1 ;;
    {% for d in range(3) %}INC LR15 {{block}} ;;{% endfor %}
    BLT.S LR11 LR15 digit_pass ;;
    # Average evenly spaced samples across one lookup bin.
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ; LD.MULT R0 LR0 {{cr.weights}} ;;
    INC LR9 {{samples - 2}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.weights}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; LD.MULT R0 LR10 {{cr.weights}} ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{q}} {{cr.samples}} LR8 ;;
sample:
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR8 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{q}} {{cr.samples}} LR8 ; BLT.S LR8 LR9 sample ;;
    INC LR10 1 ; SET LR8 CR0 ; LD.MULT R0 LR10 {{cr.weights}} ;;
    LD.MULT.CYCLIC LR8 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 LR0 4 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.samples}} LR0 ;;
sum:
    MULT.RC.VE LR0 LR0 4 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.samples}} LR0 ; BLT.S LR8 LR9 sum ;;
    SET LR14 CR0 ; INC LR6 1 ;;
    MULT.RC.VE LR0 LR0 4 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR14 {{samples + 3}} ; LD.MULT R0 LR14 {{cr.samples}} ;;
    MULT.VE LR0 CR1 4 LR0 {{ds}} {{q}} ; ACC.SUB ;;
    {% if stride == 2 %}
    SET LR8 CR0 ;;
    INC LR8 {{samples}} ;;
    ADD LR8 LR8 LR7 ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.samples}} LR8 ;;
    {% if needed > 1 %}
    BNE LR7 CR0 pair_ready ;;
    BGE.S LR6 {{cr.chunks}}.H single ;;
    INC LR7 2 ; B input_chunk ;;
pair_ready:
    DEC LR8 2 ; LD.MULT.CYCLIC LR8 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 CR1 4 LR0 {{ds}} {{q}} ; ACC.STRIDE 64 on off LR0 ; INC LR8 2 ; LD.MULT.CYCLIC LR8 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 CR1 4 LR0 {{ds}} {{q}} ; ACC.STRIDE 64 on off LR7 ; B packed ;;
single:
    {% endif %}
    LD.MULT.CYCLIC LR8 {{cr.samples}} LR0 ;;
    MULT.RC.VE LR0 CR1 4 LR0 {{ds}} {{q}} ; ACC.STRIDE 64 on off LR0 ;;
packed:
    {% endif %}
    {{ signed_zero() }}
    {% if out0_d2 > 128 %}
    BGE.S LR6 {{cr.chunks}}.H last_chunk ;;
    {{ store(ds) }}
    SET LR7 CR0 ; B input_chunk ;;
last_chunk:
    {% endif %}
    {{ store(tail) }}
    INC LR5 {{stride}} ;;
    BLT.S LR5 {{cr.widths}}.H output_column ;;
    {% for d in range(3) %}INC LR2 {{block}} ;;{% endfor %}
    INC LR4 1 ;;
    BLT.S LR4 {{cr.channels}}.H next_output ;;
    SET LR4 CR0 ; ADD LR3 LR3 {{cr.groupstep}} ;;
next_output:
    BLT.S LR1 {{cr.output_rows}} channel_out ;;
    HALT ;;
