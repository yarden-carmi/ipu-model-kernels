{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set pack = [9, 128 // in0_d3] | min %}
{% set unpack = pack > 1 and in0_d2 > 1 %}
{% set src = cr.tmp if unpack else cr.in0 %}
{% set instep = cr.workstep ~ '.L' %}
{% macro v(op, ds, extra='', q=iq) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.{{op}} {{extra}} ;;
{% endmacro %}
{% macro swish(label, ds) %}
    {% set iq = cr.spatial ~ '.H' %}
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR7 CR0 ;;
    LD.MULT R0 LR11 {{cr.neg}} ; INC LR7 2 ;;
    SET LR13 CR0 ;; INC LR13 16 ;;
    {{v('MAX', ds, '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR13', iq)}}
    {{v('ADD', ds, '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE generic ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR12', iq)}}
sw_sample_{{label}}:
    {{v('ADD', ds, '; INC LR12 1 ; ACTIVATE.QUANTIZE generic ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR12 ; BLT.S LR12 LR7 sw_sample_' ~ label, iq)}}
    INC LR11 1 ; SET LR12 CR0 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
sw_sum_{{label}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ; BLT.S LR12 LR7 sw_sum_{{label}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR13 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.tmp}} LR13 ; INC LR11 1 ;;
    DEC LR13 1 ; LD.MULT R0 LR13 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{oq}} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{oq}} ; ACC.MAX ; LD.MULT R0 LR11 {{cr.neg}} ;;
    {{v('SUB', ds, '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; INC LR13 2 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR13', iq)}}
    LD.MULT.CYCLIC LR13 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu6 {{ds}} {{iq}} {{cr.tmp}} LR13 ; INC LR11 1 ;;
    LD.MULT R0 LR11 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR13 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR13 ;;
    {# Quantize the near-binary gate to exact 0/1 against a unit-scale anchor. #}
    INC LR11 1 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR13 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
    {{v('ADD', ds, '; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR13', iq)}}
    LD.MULT R0 LR13 {{cr.tmp}} ;;
    {{v('ADD.FIRST', ds, '; LD.MULT R0 LR11 ' ~ cr.neg, iq)}}
    {{v('SUB', ds, '; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR13', iq)}}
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
{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro spatial_taps(count, label) %}
    // Weight lanes are taps; accumulator lanes are packed spatial positions.
    LD.MULT R0 LR4 {{cr.w}} ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR1 {{src}} LR0 ; INC LR4 1 ;;
    {% if count > 1 %}
    DEC LR7 1 ;;
{{label}}:
    MULT.RC.VE LR0 LR7 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR1 {{src}} LR0 ; ADD LR1 LR1 {{instep}} ; INC LR7 1 ; BLT.S LR7 LR5 {{label}} ;;
    {% endif %}
    MULT.RC.VE LR0 LR7 0 LR0 {{full}} {{iq}} ; ACC.ADD {% if count > 1 %}; INC LR7 1{% endif %} ; ADD LR1 LR1 {{instep}} ;;
{% endmacro %}
{% set digits = 3 if act_out0 in ['hardswish', 'hardsigmoid'] else 1 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
{% if unpack %}
    SET LR1 CR0 ;;
    INC LR2 40 ;;
    {{number('LR10', in0_d0 * k)}}
unpack_channel:
    SET LR14 {{instep}} ;;
unpack_group:
    SET LR5 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    {{number('LR11', pack)}}
unpack_row:
    SET LR6 {{cr.byte_lo}} ; SET LR7 {{cr.byte_hi}} ; SET LR12 {{cr.byte_lo}} ;;
    SET LR13 {{cr.byte_hi}} ; ADDB LRD6 LR5 ;;
{% for j in range((in0_d3 + 7) // 8) %}
    {% set delta = [8, in0_d3 - 8*j] | min %}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.RESHAPE LRD6 LRD12 0 {% if j %}; ADDBI LRD6 {{delta}} ; ADDBI LRD12 {{delta}}{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{cr.spatial}}.L {{iq}} {{cr.tmp}} LR2 ; DEC LR14 1 ; BEQ LR14 CR1 unpack_next ;;
    INC LR2 1 ; INC LR5 {{in0_d3}} ; DEC LR11 1 ; BNE LR11 CR1 unpack_row ;;
    INC LR1 1 ; B unpack_group ;;
unpack_next:
    INC LR2 1 ; INC LR1 1 ; DEC LR10 1 ; BNE LR10 CR1 unpack_channel ;;
    SET LR2 CR0 ;; INC LR2 40 ;;
{% endif %}
    SET LR9 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR9 {% if not loop.first %}; INC LR9 1{% endif %} ;;
{% endfor %}
    {{number('LR9', in0_d0)}}
batch:
    {{number('LR10', n)}}
    SET LR15 CR0 ;;
channel:
    {{number('LR14', out0_d2)}}
    SET LR8 LR3 ;;
row:
    SET LR4 LR15 ;;
{% for digit in range(digits) %}
    LD.MULT R0 LR4 {{cr.w}} ; SET LR1 LR2 ;;
    {{v('ADD.FIRST' if loop.first else 'ADD', full, '; INC LR4 1')}}
    {% if k // 128 %}
    SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR5 125 ;;
chunk_{{digit}}:
    {{spatial_taps(128, 'tap_' ~ digit)}}
    INC LR6 1 ;;
    BLT.S LR6 {{cr.chunks}}.L chunk_{{digit}} ;;
    {% endif %}
    {% if k % 128 %}
    SET LR5 CR0 ;;
    {% if k % 128 >= 3 %}INC LR5 {{k % 128 - 3}} ;;{% elif k % 128 == 2 %}DEC LR5 1 ;;{% endif %}
    {{spatial_taps(k % 128, 'tail_' ~ digit)}}
    {% endif %}
{% endfor %}
{% macro finish(ds, label) %}
{% if act_out0 == 'hardsigmoid' %}
    {% set iq = cr.spatial ~ '.H' %}
    LD.MULT R0 LR0 {{cr.neg}} ;;
    {{v('ADD', full, '; ACTIVATE.QUANTIZE relu6 ' ~ full ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR0', iq)}}
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    SET LR11 CR0 ;; INC LR11 11 ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR11 {{cr.neg}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; INC LR11 6 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD ;;
{% elif act_out0 == 'hardswish' %}
    BEQ {{cr.qf_out0}}.L {{cr.chunks}}.H lut_swish_{{label}} ;;
    {% set q = cr.spatial ~ '.H' %}
    SET LR11 CR0 ;; INC LR11 14 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    {{v('MAX', ds, '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ q ~ ' ' ~ cr.tmp ~ ' LR0', q)}}
    SET LR12 CR1 ;;
    {% if out0_d3 < 128 %}
    {{number('LR13', out0_d3)}}
    {{v('ADD', ds, '; INC LR11 3 ; LD.MULT R0 LR11 ' ~ cr.neg, q)}}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; AGG.SUM.FIRST LR13 {{full}} ; LD.MULT R0 LR0 {{cr.tmp}} ; DEC LR11 3 ; ACTIVATE.QUANTIZE relu6 {{cr.full}}.H {{q}} {{cr.tmp}} LR12 ;;
    {% else %}
    {{v('ADD', ds, '; LD.MULT R0 LR0 ' ~ cr.tmp ~ ' ; ACTIVATE.QUANTIZE relu6 ' ~ ds ~ ' ' ~ q ~ ' ' ~ cr.tmp ~ ' LR12', q)}}
    {% endif %}
    {{v('SUB', ds, '; INC LR12 1 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ q ~ ' ' ~ cr.tmp ~ ' LR12 ; LD.MULT R0 LR11 ' ~ cr.neg, q)}}
    {{v('SUB', ds, '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ q ~ ' ' ~ cr.tmp ~ ' LR12', q)}}
    {% for part in range(2) %}
    SET LR12 CR0 ;;
    {% if part %}INC LR12 2 ;;{% endif %}
    LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR12 3 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR12 ; DEC LR11 1 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    {% endfor %}
    SET LR12 CR1 ;; LD.MULT R0 LR12 {{cr.tmp}} ;; INC LR12 2 ;;
    LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD.FIRST ; INC LR12 2 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR11 3 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR11 {{cr.neg}} LR0 ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.SUB ; B store_{{label}} ;;
lut_swish_{{label}}:
    {{swish(label, ds)}}
store_{{label}}:
{% else %}
    {{activation(label, ds)}}
{% endif %}
{% set func = 'identity' %}
    ACTIVATE.QUANTIZE {{func}} {{ds}} {{oq}} {{cr.out0}} LR8 ;;
{% endmacro %}
    {{finish(cr.spatial ~ '.L', 'output')}}
    DEC LR14 1 ; BEQ LR14 CR1 channel_done ;;
    INC LR2 1 ; ADD LR8 LR8 {{cr.workstep}}.H ; B row ;;
channel_done:
    SUB LR2 LR2 {{instep}} ; SET LR15 LR4 ;;
    INC LR2 1 ;;
    INC LR3 1 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    SUB LR2 LR1 {{instep}} ; ADD LR3 LR8 CR1 ; DEC LR9 1 ; BNE LR9 CR1 batch ;;
    HALT ;;
