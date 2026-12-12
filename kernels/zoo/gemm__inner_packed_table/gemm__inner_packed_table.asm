{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set mac_ds = cr.tail ~ '.L' if n <= 128 else full %}
{% set digits = 3 %}
{% macro v(op, ds, extra='', q=iq) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.{{op}} {{extra}} ;;
{% endmacro %}
{% macro swish(label, ds) %}
    SET LR11 CR0 ; SET LR12 CR0 ;;
    LD.MULT R0 LR11 {{cr.neg}} ;;
    SET LR13 CR0 ;; INC LR13 16 ;;
    {{v('MAX', ds, '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR13')}}
    {{v('ADD', ds, '; INC LR11 1 ; LD.MULT R0 LR11 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE generic ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR12')}}
{% for i in range(3) %}
    {{v('ADD', ds, '; INC LR12 1 ; ACTIVATE.QUANTIZE generic ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR12')}}
{% endfor %}
    INC LR11 1 ; SET LR12 CR0 ; LD.MULT R0 LR11 {{cr.neg}} ;;
    LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
{% for i in range(2) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR12 {{cr.tmp}} LR0 ;;
{% endfor %}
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
{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR9 CR0 ;; DEC LR9 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR9 ; INC LR9 1 ;;
{% endfor %}
    {{number('LR6', in0_d0)}}
batch:
    SET LR9 CR0 ;;
column:
    SET LR10 CR0 ; SET LR15 LR2 ; SET LR8 LR9 ;;
row:
    SET LR14 CR0 ; SET LR4 CR0 ;; DEC LR4 1 ;;
tile:
    SET LR1 LR15 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% for digit in range(digits) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{mac_ds}} {{iq}} ; {{'ACC.ADD.FIRST' if loop.first else 'ACC.ADD'}} ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% endfor %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
{% macro tap(last=false, branch='') %}
{% for digit in range(digits) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{mac_ds}} {{iq}} ; ACC.ADD {% if not loop.last or not last %}; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endif %} ;;
{% endfor %}
    ADD LR1 LR1 {{cr.instep}} {% if not last %}; LD.MULT R0 LR1 {{cr.in0}}{% endif %} {{branch}} ;;
{% endmacro %}
{% if k <= 32 %}
{% for i in range(k) %}{{tap(loop.last)}}{% endfor %}
{% else %}
    INC LR5 2 ;;
tap_loop:
    {{tap(false, '; INC LR5 1 ; BLT.S LR5 ' ~ cr.k ~ ' tap_loop')}}
    {{tap(true)}}
{% endif %}
    INC LR14 1 ;;
{% macro finish(ds, label) %}
{% if act_out0 == 'hardsigmoid' %}
    LD.MULT R0 LR0 {{cr.neg}} ;;
    {% set gateq = cr.body ~ '.H' %}
    {{v('ADD', full, '; ACTIVATE.QUANTIZE relu6 ' ~ full ~ ' ' ~ gateq ~ ' ' ~ cr.tmp ~ ' LR0')}}
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    {{v('ADD.FIRST', full, '; LD.MULT R0 LR0 ' ~ cr.neg, gateq)}}
    {{v('SUB', full)}}
{% elif act_out0 == 'hardswish' %}
    // The gate product avoids the LUT's quantization step close to zero.
    // Keep the shifted LUT refinement for the e4 output format.
    BEQ {{cr.qf_out0}}.L {{cr.body}}.H lut_swish_{{label}} ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR0 ; SET LR11 CR0 ;;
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
{% set func = 'generic' if act_out0 == 'hardsigmoid' else 'identity' %}
    ACTIVATE.QUANTIZE {{func}} {{ds}} {{oq}} {{cr.out0}} LR3 ;;
{% endmacro %}
{% if n % 128 and n > 128 %}
    BEQ LR14 {{cr.tiles}} channel_tail ;;
    {{finish(full, 'body')}}
    INC LR3 1 ; B tile ;;
channel_tail:
    {{finish(cr.tail ~ '.L', 'tail')}}
{% else %}
    {{finish(cr.tail ~ '.L', 'all')}}
    BLT.S LR14 {{cr.tiles}} more_tiles ;;
{% endif %}
    INC LR3 1 ; INC LR10 1 ;;
    {{number('LR5', in0_d2)}}
    BEQ LR10 LR5 next_column ;;
    INC LR8 {{in0_d3}} ;;
    {{number('LR5', (128 // in0_d3) * in0_d3)}}
    BLT.S LR8 LR5 row ;;
    SET LR8 LR9 ; INC LR15 1 ; B row ;;
next_column:
    INC LR9 1 ;;
    {{number('LR5', in0_d3)}}
    BLT.S LR9 LR5 column ;;
    DEC LR6 1 ;;
    BEQ LR6 CR0 done ;;
    // LR1 is the last pixel's channel-strided pointer; rewind its height row.
    {{number('LR5', (in0_d2 - 1) // (128 // in0_d3))}}
    SUB LR2 LR1 LR5 ; B batch ;;
more_tiles:
    INC LR3 1 ; B tile ;;
done:
    HALT ;;
