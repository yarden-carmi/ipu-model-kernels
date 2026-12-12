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
    SET LR14 CR0 ;; INC LR14 6 ;;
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
    SET LR0 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR9 {% if not loop.first %}; INC LR9 1{% endif %} ;;
{% endfor %}
{% if false %}
{% if m == 1 %}
    SET LR8 CR1 ;;
{% else %}
    {{number('LR8', m)}}
{% endif %}
    SET LR3 CR0 ;;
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
    SET LR1 LR2 ; SET LR14 CR0 ; LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    SET LR6 CR0 ;; DEC LR6 1 ;;
{% if k > 128 %}
    SET LR13 CR0 ;; INC LR13 128 ;;
{% endif %}
{% for j in range((k + 252) // 255) %}
    DEC LR14 {{[255, k - 2 - 255*j]|min}} ;;
{% endfor %}
    {{v('ADD.FIRST', full, '; LD.MULT R0 LR4 ' ~ cr.w ~ ' ; INC LR4 1')}}
    {{v('ADD', full, '; LD.MULT R0 LR4 ' ~ cr.w ~ ' ; INC LR4 1')}}
    {{v('ADD', full, '; LD.MULT R0 LR1 ' ~ cr.in0)}}
{% macro tap(digits, next_input, branch='') %}
{% if k > 128 %}
    INC LR6 1 ;;
    BNE LR6 LR13 no_chunk_{{digits}}_{{next_input}} ;;
    SET LR6 CR0 ; INC LR1 1 ;;
    LD.MULT R0 LR1 {{cr.in0}} ;;
no_chunk_{{digits}}_{{next_input}}:
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% else %}
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR6 1 ;;
{% endif %}
{% for d in range(digits - 1) %}
    MULT.RC.VE LR0 LR6 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% endfor %}
    MULT.RC.VE LR0 LR6 0 LR0 {{full}} {{iq}} ; ACC.ADD {% if digits < 3 %}; INC LR4 {{3 - digits}} {% endif %}
    {% if next_input %}; INC LR14 1 {{branch}}{% endif %} ;;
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
    DEC LR8 1 ; ADD LR2 LR2 {{cr.instep}} ;;
    INC LR3 1 ; BNE LR8 CR0 pixel ;;
    HALT ;;
{% endif %}

{# Stream the seed's output-channel tiles. The input scalar is selected
   directly from its packed row; a span ends at a row or pixel boundary. #}
    SET LR15 CR0 ; SET LR3 CR0 ;;
    {{number('LR8', in0_d0)}}
batch:
    {{number('LR5', in0_d1)}}
group:
    SET LR2 LR15 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    INC LR9 16 ; DEC LR7 1 ;;
pixel:
    SET LR4 CR0 ; SET LR10 {{cr.tiles}} ;;
    DEC LR4 1 ;;
tile:
    SET LR1 LR2 ; SET LR6 LR7 ; LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    {{v('ADD.FIRST', full, '; LD.MULT R0 LR4 ' ~ cr.w ~ ' ; INC LR4 1')}}
    {{v('ADD', full, '; LD.MULT R0 LR4 ' ~ cr.w ~ ' ; INC LR4 1')}}
    {{v('ADD', full, '; LD.MULT.CYCLIC LR4 ' ~ cr.w ~ ' LR0 ; INC LR4 1 ; SET LR11 ' ~ cr.inner)}}
chunk:
    SET LR12 CR0 ; SET LR13 LR11 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    INC LR12 127 ;;
    SUB LR12 LR12 LR6 ;;
    BLT.S LR11 LR12 chunk_size ;;
    SET LR13 LR12 ;;
chunk_size:
    SUB LR11 LR11 LR13 ; ADD LR13 LR13 LR6 ;;
    DEC LR13 2 ;;
    BLT.S LR13 LR6 last_tap ;;
tap:
    MULT.RC.VE LR0 LR6 0 LR0 {{full}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 3 ; INC LR6 1 ; BLT.S LR6 LR13 tap ;;
last_tap:
    MULT.RC.VE LR0 LR6 0 LR0 {{full}} {{iq}} ; ACC.ADD ; INC LR6 1 ; BEQ LR11 CR0 finish_tile ;;
    SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 3 ; INC LR1 1 ; DEC LR6 1 ; B chunk ;;
finish_tile:
    INC LR4 2 ;;
    {{activation('packed', full)}}
    BEQ LR10 CR1 last_tile ;;
    ACTIVATE.QUANTIZE identity {{full}} {{oq}} {{cr.out0}} LR3 ; DEC LR10 1 ;;
    INC LR3 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{oq}} {{cr.out0}} LR3 ;;
    DEC LR5 1 ; DEC LR9 1 ; INC LR3 1 ;;
    BEQ LR5 CR0 end_batch ;;
    BEQ LR9 CR0 next_group ;;
    SET LR2 LR1 ; SET LR7 LR6 ; SET LR14 CR0 ;;
    INC LR14 127 ;;
    BNE LR7 LR14 pixel ;;
    INC LR2 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ; B pixel ;;
next_group:
    ADD LR15 LR15 {{cr.pitch}} ; B group ;;
end_batch:
    ADD LR15 LR15 {{cr.pitch}} ; DEC LR8 1 ;;
    BNE LR8 CR0 batch ;;
    HALT ;;
