{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro v(op, ds, extra='', q=iq) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.{{op}} {{extra}} ;;
{% endmacro %}
{% macro gate_swish(ds) %}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.tmp}} LR0 ; SET LR11 CR0 ;;
    INC LR11 9 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    {{v('ADD', ds, '; INC LR11 1 ; ACTIVATE.QUANTIZE relu6 ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR11')}}
    LD.MULT R0 LR11 {{cr.neg}} ;;
    {{v('ADD.FIRST', ds, '; INC LR11 1 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR11')}}
    LD.MULT.CYCLIC LR11 {{cr.tmp}} LR0 ;;
    DEC LR11 1 ; LD.MULT R0 LR11 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.tmp}} LR11 ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR11 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ;;
{% endmacro %}
{% macro swish(label, ds) %}
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR7 CR0 ;;
    LD.MULT R0 LR11 {{cr.neg}} ; INC LR7 2 ;;
    SET LR13 CR0 ;; INC LR13 16 ;;
    {{v('MAX', ds, '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR13')}}
    {{v('ADD', ds, '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE generic ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR12')}}
sw_sample_{{label}}:
    {{v('ADD', ds, '; INC LR12 1 ; ACTIVATE.QUANTIZE generic ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR12 ; BLT.S LR12 LR7 sw_sample_' ~ label)}}
    INC LR11 1 ; SET LR12 CR0 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
sw_sum_{{label}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ; BLT.S LR12 LR7 sw_sum_{{label}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR13 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.tmp}} LR13 ; INC LR11 1 ;;
    DEC LR13 1 ; LD.MULT R0 LR13 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{oq}} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{oq}} ; ACC.MAX ; LD.MULT R0 LR11 {{cr.neg}} ;;
    {{v('SUB', ds, '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; INC LR13 2 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR13')}}
    LD.MULT.CYCLIC LR13 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu6 {{ds}} {{iq}} {{cr.tmp}} LR13 ; INC LR11 1 ;;
    LD.MULT R0 LR11 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR13 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR13 ;;
    {# Quantize the near-binary gate to exact 0/1 against a unit-scale anchor. #}
    INC LR11 1 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR13 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
    {{v('ADD', ds, '; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR13')}}
    LD.MULT R0 LR13 {{cr.tmp}} ;;
    {{v('ADD.FIRST', ds, '; LD.MULT R0 LR11 ' ~ cr.neg)}}
    {{v('SUB', ds, '; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR13')}}
    LD.MULT.CYCLIC LR13 {{cr.tmp}} LR0 ;;
    DEC LR13 2 ; LD.MULT R0 LR13 {{cr.tmp}} ;;
    {# Form the small-x contribution before adding the complementary table result. #}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.tmp}} LR13 ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR13 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR13 2 ; LD.MULT.CYCLIC LR13 {{cr.tmp}} LR0 ;;
    DEC LR13 1 ; LD.MULT R0 LR13 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{oq}} ; ACC.SUB ;;
{% endmacro %}
{% macro activation(label, ds) %}
    {% set oq = iq %}
    # Average shifted LUT lookups, then blend in a quadratic near zero.
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    LD.MULT R0 LR11 {{cr.neg}} ;;
    INC LR13 32 ; ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR13 ;;
    {{v('MAX', ds, '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg)}}
    {{v('ADD', ds, '; INC LR11 5 ; LD.MULT R0 LR11 ' ~ cr.neg)}}
    {{v('ADD', ds, '; DEC LR11 4 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE generic ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR12')}}
    SET LR7 CR0 ;; INC LR7 30 ;;
sample_{{label}}:
    {{v('ADD', ds, '; INC LR12 1 ; ACTIVATE.QUANTIZE generic ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR12 ; BLT.S LR12 LR7 sample_' ~ label)}}
    INC LR11 1 ; SET LR12 CR0 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
    INC LR13 1 ; MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.tmp}} LR13 ;;
    LD.MULT R0 LR13 {{cr.tmp}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
sum_{{label}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ; BLT.S LR12 LR7 sum_{{label}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ;;
    DEC LR13 1 ; LD.MULT.CYCLIC LR13 {{cr.tmp}} LR0 ;;
    INC LR13 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.tmp}} LR13 ;;
    INC LR11 7 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.MAX ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    {{v('SUB', ds, '; INC LR13 1 ; ACTIVATE.QUANTIZE relu6 ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR13')}}
    LD.MULT R0 LR13 {{cr.tmp}} ;;
    {{v('SUB.FIRST', ds, '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg)}}
    {{v('ADD', ds, '; ACTIVATE.QUANTIZE relu ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR13 ; DEC LR11 4')}}
    LD.MULT R0 LR11 {{cr.neg}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; INC LR11 5 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    {{v('ADD', ds, '; INC LR13 1 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR13')}}
    LD.MULT R0 LR13 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; DEC LR13 2 ; LD.MULT R0 LR13 {{cr.tmp}} ;;
    {{v('SUB', ds, '; INC LR13 2 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR13', oq)}}
    LD.MULT R0 LR13 {{cr.tmp}} ;;
    DEC LR13 1 ; LD.MULT.CYCLIC LR13 {{cr.tmp}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; DEC LR13 1 ; LD.MULT R0 LR13 {{cr.tmp}} ;;
    {{v('ADD', ds, '', oq)}}
{% endmacro %}
{% macro taps(count, label, ds) %}
    # Keep the pixel's input chunk in R0 and stream one weight row ahead.
    LD.MULT R0 LR1 {{cr.in0}} ; SET LR8 CR0 ; SET LR7 CR0 ;;
    INC LR1 1 ; DEC LR8 1 {% if count > 2 %}; INC LR7 {{count-2}}{% endif %} ;;
{{label}}:
    MULT.RC.VE LR0 LR8 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR8 1 {% if count > 1 %}; BLT.S LR8 LR7 {{label}}{% endif %} ;;
{% endmacro %}
{% set reuse_pixel = act_out0 == 'hardswish' and k < 128 %}
{% set shorten_wide = reuse_pixel and k >= 16 %}
{# The wide-output path keeps two full digits and a short third residual. #}
{% set retained = [2, k // 4]|max %}
{% macro resident_taps(label, ds) %}
    # The bias word resets the lane cursor. Peel lane zero so the loop
    # can advance the cursor in the same word as each remaining MAC.
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% if k > 1 %}
{{label}}:
    MULT.RC.VE LR0 LR8 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR8 1 {% if k > 2 %}; BLT.S LR8 LR14 {{label}}{% endif %} ;;
{% endif %}
{% endmacro %}
{% macro group(label, ds, wide) %}
{{label}}:
    # One accumulator lane per output channel, starting from the folded bias.
{% if reuse_pixel %}
    LD.MULT R0 LR2 {{cr.in0}} ;;
{% endif %}
{% set short_digit = wide and shorten_wide %}
{% for digit in range(3 if act_out0 == 'hardswish' else 1) %}
{% if reuse_pixel %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; SET LR8 CR0 ;;
    {% if short_digit and digit == 2 %}
    # Apply the final residual only to the first part of the dot product.
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
partial_{{label}}:
    MULT.RC.VE LR0 LR8 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR8 1 ; BLT.S LR8 LR6 partial_{{label}} ;;
    {% else %}
    {{resident_taps('resident_'~label~digit, ds)}}
    {% endif %}
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; SET LR6 CR0 ; SET LR1 LR2 ;;
{% if k//128 %}
chunk_{{label}}_{{digit}}:
    {{taps(128, 'tap_'~label~digit, ds)}}
    INC LR6 1 ;;
    BLT.S LR6 {{cr.chunks}} chunk_{{label}}_{{digit}} ;;
{% endif %}
{% if k%128 %}
    {{taps(k%128, 'rem_'~label~digit, ds)}}
{% endif %}
{% endif %}
{% endfor %}
{% if act_out0 == 'hardsigmoid' %}
    SET LR11 CR0 ;;
    LD.MULT R0 LR11 {{cr.neg}} ;;
    {{v('ADD', ds, '; ACTIVATE.QUANTIZE relu6 ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR0')}}
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    {{v('ADD.FIRST', ds, '; LD.MULT R0 LR11 ' ~ cr.neg)}}
    {{v('SUB', ds)}}
{% elif act_out0 == 'hardswish' %}
    {% if wide %}
    {{gate_swish(ds)}}
    {% else %}
    {{swish(label,ds)}}
    {% endif %}
{% else %}
    {{activation(label,ds)}}
{% endif %}
    ACTIVATE.QUANTIZE {{'generic' if act_out0 == 'hardsigmoid' else 'identity'}} {{ds}} {{oq}} {{cr.out0}} LR3 ; INC LR3 1 ; INC LR5 1 ; {% if short_digit %}INC LR4 {{k-retained}}{% else %}SET LR1 LR2{% endif %} ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
{% endmacro %}
{% macro pixels(label, wide=false) %}
pixel_{{label}}:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR1 LR2 ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% if n//128 %}
    {{group('full_'~label,full,wide)}}
    BLT.S LR5 {{cr.blocks}} full_{{label}} ;;
{% endif %}
{% if n%128 %}
    {{group('tail_'~label,cr.tail~'.L',wide)}}
{% endif %}
    ADD LR2 LR2 {{cr.instep}} ; INC LR10 1 ;;
    BLT.S LR10 {{cr.m}} pixel_{{label}} ;;
    HALT ;;
{% endmacro %}
{% set dispatch = ' ; BEQ ' ~ oq ~ ' ' ~ cr.full ~ '.H pixel_wide' if act_out0 == 'hardswish' else '' %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR9 CR0 ; DEC LR3 1 {% if shorten_wide %}; SET LR6 CR0{% endif %} ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR9 {% if loop.first and shorten_wide %}; INC LR6 {{retained-2}}{% endif %}{% if not loop.first %}; INC LR9 1{% endif %}{% if loop.last %} ; SET LR10 CR0 {% if not (reuse_pixel and k > 2) %}{{dispatch}}{% endif %}{% endif %} ;;
{% endfor %}
{% if reuse_pixel and k > 2 %}
    SET LR14 CR0 ;; INC LR14 {{k-2}}{{dispatch}} ;;
{% endif %}
    {{pixels('standard')}}
{% if act_out0 == 'hardswish' %}
    {{pixels('wide',true)}}
{% endif %}
