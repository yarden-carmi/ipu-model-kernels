{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro v(op, ds, extra='', q=iq) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.{{op}} {{extra}} ;;
{% endmacro %}
{% macro swish(label, ds) %}
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    LD.MULT R0 LR11 {{cr.neg}} ; INC LR14 2 ;;
    SET LR13 CR0 ;; INC LR13 16 ;;
    {{v('MAX', ds, '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR13')}}
    {{v('ADD', ds, '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE generic ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR12')}}
sw_sample_{{label}}:
    {{v('ADD', ds, '; INC LR12 1 ; ACTIVATE.QUANTIZE generic ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR12 ; BLT.S LR12 LR14 sw_sample_' ~ label)}}
    INC LR11 1 ; SET LR12 CR0 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
sw_sum_{{label}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ; BLT.S LR12 LR14 sw_sum_{{label}} ;;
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
    SET LR14 CR0 ;; INC LR14 30 ;;
sample_{{label}}:
    {{v('ADD', ds, '; INC LR12 1 ; ACTIVATE.QUANTIZE generic ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR12 ; BLT.S LR12 LR14 sample_' ~ label)}}
    INC LR11 1 ; SET LR12 CR0 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
    INC LR13 1 ; MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.tmp}} LR13 ;;
    LD.MULT R0 LR13 {{cr.tmp}} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
sum_{{label}}:
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ; BLT.S LR12 LR14 sum_{{label}} ;;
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
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR15 CR0 ;;
    SET LR9 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR9 {% if not loop.first %}; INC LR9 1{% endif %} ;;
{% endfor %}
{% if act_out0 == 'hardswish' and n <= 128 and k <= 32 %}
    BEQ {{oq}} {{cr.pitch}}.H wide_batch ;;
{% endif %}
    {{number('LR9', in0_d0)}}
batch:
    {{number('LR7', out0_d2)}}
    SET LR5 CR0 ;;
column:
    {{number('LR8', out0_d3)}}
    SET LR6 LR5 ; SET LR3 LR15 ;;
pixel:
{% if act_out0 == 'hardswish' %}
    BEQ {{cr.qf_in0}}.L {{cr.body}}.L residual_bank ;;
    BEQ {{cr.qf_out0}}.L {{cr.body}}.H residual_bank ;;
{% endif %}
    SET LR4 CR0 ; SET LR10 {{cr.tiles}} ;;
{% if act_out0 == 'hardswish' %}
    B bank_ready ;;
residual_bank:
    {{number('LR4', 3 * ((n + 127) // 128) * (k + 1))}}
    SET LR10 {{cr.tiles}} ;;
bank_ready:
{% endif %}
    DEC LR4 1 ;;
tile:
    SUB LR1 LR2 {{cr.instep}} ; SET LR14 CR0 ; LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
{% for j in range((k + 252) // 255) %}
    DEC LR14 {{[255, k - 2 - 255*j]|min}} ;;
{% endfor %}
    {{v('ADD.FIRST', full, '; LD.MULT R0 LR4 ' ~ cr.w ~ ' ; INC LR4 1')}}
    {{v('ADD', full, '; LD.MULT R0 LR4 ' ~ cr.w ~ ' ; INC LR4 1')}}
    {{v('ADD', full, '; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; ADD LR1 LR1 ' ~ cr.instep)}}
{% macro tap(digits, next_input, branch='') %}
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% for d in range(digits - 1) %}
    MULT.RC.VE LR0 LR6 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% endfor %}
    MULT.RC.VE LR0 LR6 0 LR0 {{full}} {{iq}} ; ACC.ADD {% if digits < 3 %}; INC LR4 {{3 - digits}} {% endif %}
    {% if next_input %}; LD.MULT R0 LR1 {{cr.in0}} ; ADD LR1 LR1 {{cr.instep}} ; INC LR14 1 {{branch}}{% endif %} ;;
{% endmacro %}
{% if act_out0 == 'hardswish' %}
    BEQ {{cr.qf_out0}}.L {{cr.body}}.H precise_tap ;;
    BEQ {{cr.qf_in0}}.L {{cr.body}}.L residual_tap ;;
{% endif %}
{% if k > 1 %}
tap:
    {{tap(1, true, '; BLT.S LR14 CR0 tap')}}
{% endif %}
    {{tap(1, false)}}
{% if act_out0 == 'hardswish' %}
    B finish_tile ;;
residual_tap:
{% if k > 1 %}
    {{tap(2, true, '; BLT.S LR14 CR0 residual_tap')}}
{% endif %}
    {{tap(2, false)}}
    B finish_tile ;;
precise_tap:
{% if k > 1 %}
    {{tap(3, true, '; BLT.S LR14 CR0 precise_tap')}}
{% endif %}
    {{tap(3, false)}}
finish_tile:
{% endif %}
{% macro finish(ds, label) %}
{% if act_out0 == 'hardsigmoid' %}
    LD.MULT R0 LR0 {{cr.neg}} ;;
    {{v('ADD', full, '; ACTIVATE.QUANTIZE relu6 ' ~ full ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR0')}}
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    {{v('ADD.FIRST', full, '; LD.MULT R0 LR0 ' ~ cr.neg)}}
    {{v('SUB', full)}}
{% elif act_out0 == 'hardswish' %}
    // The gate product avoids the LUT's quantization step close to zero.
    // Keep the shifted LUT refinement for the e4 output format.
    BEQ {{cr.qf_out0}}.L {{cr.body}}.H lut_swish_{{label}} ;;
    SET LR11 CR0 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    {{v('MAX', ds, '; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR0')}}
    INC LR11 9 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    {{v('ADD', ds, '; INC LR11 1 ; ACTIVATE.QUANTIZE relu6 ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR11')}}
    INC LR11 1 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; DEC LR11 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR11 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
    B store_{{label}} ;;
lut_swish_{{label}}:
    {{swish(label, ds)}}
store_{{label}}:
{% else %}
    {{activation(label, ds)}}
{% endif %}
{% endmacro %}
    {{finish(full, 'row')}}
{% set func = 'generic' if act_out0 == 'hardsigmoid' else 'identity' %}
    BEQ LR10 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{func}} {{full}} {{oq}} {{cr.out0}} LR3 ; DEC LR10 1 ;;
    INC LR3 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{func}} {{cr.tail}}.L {{oq}} {{cr.out0}} LR3 ;
        DEC LR8 1 ; INC LR6 1 ; BEQ LR8 CR1 column_end ;;
    ADD LR3 LR3 {{cr.pitch}}.L ; B pixel ;;
column_end:
    DEC LR7 1 ; ADD LR15 LR15 {{cr.tiles}} ; BEQ LR7 CR1 batch_end ;;
    INC LR5 {{in0_d3}} ;;
    {{number('LR14', [4,[1,2*(64//in0_d3)]|max]|min * in0_d3)}}
    BNE LR5 LR14 column ;;
    SET LR5 CR0 ; INC LR2 1 ; B column ;;
batch_end:
    SET LR2 LR1 ; INC LR3 1 ; DEC LR9 1 ;;
    INC LR2 1 ; SET LR15 LR3 ; BNE LR9 CR0 batch ;;
    HALT ;;
{% if act_out0 == 'hardswish' and n <= 128 and k <= 32 %}
wide_batch:
    {{number('LR9', in0_d0)}}
wide_next_batch:
    {{number('LR7', out0_d2)}}
    SET LR5 CR0 ;;
wide_column:
    {{number('LR8', out0_d3)}}
    SET LR6 LR5 ; SUB LR3 LR15 {{cr.pitch}}.L ;;
wide_pixel:
    SET LR4 CR0 ; SET LR1 LR2 ; LD.MULT R0 LR0 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{iq}} ; ACC.ADD.FIRST ; INC LR4 3 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
{% for t in range(k) %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{full}} {{iq}} ; ACC.ADD ; ADD LR1 LR1 {{cr.instep}} {% if not loop.last %}; INC LR4 3 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0{% else %}; SET LR11 CR0 ; LD.MULT R0 LR0 {{cr.neg}}{% endif %} ;;
{% endfor %}
    {{v('MAX', full, '; INC LR11 9 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE identity ' ~ full ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR0')}}
    {{v('ADD', full, '; INC LR11 1 ; ACTIVATE.QUANTIZE relu6 ' ~ full ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR11')}}
    INC LR11 1 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{iq}} ; ACC.ADD.FIRST ; DEC LR11 1 ; ACTIVATE.QUANTIZE identity {{full}} {{iq}} {{cr.tmp}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR11 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{iq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{oq}} {{cr.out0}} LR3 ; ADD LR3 LR3 {{cr.pitch}}.L ; DEC LR8 1 ; INC LR6 1 ; BNE LR8 CR1 wide_pixel ;;
wide_column_end:
    DEC LR7 1 ; INC LR15 1 ; BEQ LR7 CR1 wide_batch_end ;;
    INC LR5 {{in0_d3}} ;;
    {{number('LR14', [4,[1,2*(64//in0_d3)]|max]|min * in0_d3)}}
    BNE LR5 LR14 wide_column ;;
    SET LR5 CR0 ; INC LR2 1 ; B wide_column ;;
wide_batch_end:
    SUB LR2 LR1 {{cr.instep}} ; INC LR3 1 ; DEC LR9 1 ;;
    INC LR2 1 ; SET LR15 LR3 ; BNE LR9 CR0 wide_next_batch ;;
    HALT ;;
{% endif %}
