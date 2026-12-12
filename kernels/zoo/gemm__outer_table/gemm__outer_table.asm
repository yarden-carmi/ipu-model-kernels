{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro v(op, ds, extra='', q=iq) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.{{op}} {{extra}} ;;
{% endmacro %}
{% macro sw_const(i) %}
    SET LR6 CR0 ;; INC LR6 {{i}} ; LD.MULT R0 LR6 {{cr.neg}} ;;
{% endmacro %}
{% macro pos(reg,i) %}
    SET {{reg}} CR0 {% if i == 0 %};;{% else %};; INC {{reg}} {{i}} ;;{% endif %}
{% endmacro %}
{% macro digits(at, ds, q, count) %}
    {{pos('LR6',at)}}
    {% for i in range(count) %}
    ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR6 ;;
    {% if not loop.last %}LD.MULT R0 LR6 {{cr.tmp}} ;; {{v('SUB', ds, '; INC LR6 1',q)}}{% endif %}
    {% endfor %}
{% endmacro %}
{% macro read_digits(at, ds, q, op, count, scalar='CR1') %}
    {{pos('LR6',at)}}
    LD.MULT R0 LR6 {{cr.tmp}} ;;
    {% for i in range(count) %}
    MULT.VE LR0 {{scalar}} 0 LR0 {{ds}} {{q}} ; ACC.{{op}} {% if not loop.last %}; INC LR6 1 ; LD.MULT R0 LR6 {{cr.tmp}}{% endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro precise_swish(ds) %}
    {% set q = cr.full ~ '.H' %}
    {# t = max(x+3,0); retain its digits for the positive linear tail. #}
    {{sw_const(9)}}
    {{v('ADD',ds)}}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.MAX ;;
    {{digits(0,ds,q,4)}}
    {{sw_const(11)}}
    {{v('ADD.FIRST',ds)}}
    {{read_digits(0,ds,q,'SUB',4)}}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.MAX ;;
    {{digits(4,ds,q,4)}}
    {# c = 3 - max(6-t,0), u = c+3. #}
    {{sw_const(9)}}
    {{v('ADD.FIRST',ds)}}
    {{read_digits(4,ds,q,'SUB',4)}}
    {{digits(8,ds,q,2)}}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
    {{read_digits(8,ds,q,'ADD',2,cr.sixth)}}
    {{digits(8,ds,q,2)}}
    {{sw_const(11)}}
    {{v('ADD.FIRST',ds)}}
    {{read_digits(4,ds,q,'SUB',4)}}
    {{digits(12,ds,q,2)}}
    {{sw_const(12)}}
    {{v('ADD.FIRST',ds)}}
    {{read_digits(0,ds,q,'ADD',4)}}
    MULT.EE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.MAX ;;
    {% for i in range(2) %}
    {{pos('LR6',12+i)}}
    LD.MULT.CYCLIC LR6 {{cr.tmp}} LR0 ;;
    {{pos('LR6',8)}}
    LD.MULT R0 LR6 {{cr.tmp}} ;;
    {% for j in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; ACC.ADD {% if not loop.last %}; INC LR6 1 ; LD.MULT R0 LR6 {{cr.tmp}}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {{sw_const(13)}}
    {{v('ADD',ds)}}
    {{v('SUB',ds)}}
    {{pos('LR6',10)}}
    LD.MULT.CYCLIC LR6 {{cr.neg}} LR0 ;;
    {{sw_const(4)}}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD ;;
{% endmacro %}
{% macro gate_swish(ds) %}
    {% set oq = cr.full ~ '.H' %}
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.tmp}} LR0 ; SET LR6 CR0 ;;
    INC LR6 9 ; LD.MULT R0 LR6 {{cr.neg}} ;;
    {{v('ADD', ds, '; INC LR6 1 ; ACTIVATE.QUANTIZE relu6 ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR6')}}
    LD.MULT R0 LR6 {{cr.neg}} ;;
    {{v('ADD.FIRST', ds, '; INC LR6 1 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ oq ~ ' ' ~ cr.tmp ~ ' LR6')}}
    LD.MULT.CYCLIC LR6 {{cr.tmp}} LR0 ;;
    DEC LR6 1 ; LD.MULT R0 LR6 {{cr.tmp}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{oq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.tmp}} LR6 ;;
    LD.MULT.CYCLIC LR0 {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR6 {{cr.tmp}} ;;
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
{# Each tap loads one packed spatial row from the next input channel. #}
{% macro taps_height(count, label, ds) %}
    LD.MULT R0 LR4 {{cr.w}} ;;
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; INC LR4 1 ;;
    INC LR1 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; AGG.SUM LR0 {{ds}} ;;
{% endmacro %}
{% macro packed_dot(label,ds) %}
    SET LR4 LR10 ; SET LR12 LR9 ;;
{% for digit in range(2 if act_out0 == 'hardsigmoid' else 3) %}
    LD.MULT R0 LR12 {{cr.b}} ; SET LR1 LR2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; INC LR12 1 ;;
{% if k // 128 %}
    SET LR6 CR0 ;; INC LR6 {{k // 128}} ;;
chunk_{{label}}_{{digit}}:
    {{taps_height(128, 'tap_'~label~digit, ds)}}
    DEC LR6 1 ;; BNE LR6 CR0 chunk_{{label}}_{{digit}} ;;
{% endif %}
{% if k % 128 %}
    {{taps_height(k % 128, 'rem_'~label~digit, ds)}}
{% endif %}
{% endfor %}
{% endmacro %}
{% macro clamp_sigmoid(ds) %}
    LD.MULT R0 LR0 {{cr.neg}} ;;
    {{v('ADD',ds,'; ACTIVATE.QUANTIZE relu6 ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR0')}}
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    {{v('ADD.FIRST',ds,'; LD.MULT R0 LR0 ' ~ cr.neg)}}
    {{v('SUB',ds)}}
{% endmacro %}
{% if false %}
{% set width = out0_d3 %}
{% set pack = [4,[1,2*(64//width)]|max]|min %}
{% set store_act = 'identity' if act_out0 == 'hardswish' else 'generic' %}
{% macro store(ds) %}
    INC LR3 1 ; ACTIVATE.QUANTIZE {{store_act}} {{ds}} {{oq}} {{cr.out0}} LR3 ;;
{% endmacro %}
{% macro pair(ds) %}
    {{store(ds)}}
    INC LR3 1 ; ACTIVATE.QUANTIZE generic CR0.L {{oq}} {{cr.out0}} LR3 ;;
{% endmacro %}
{% macro unpack(count, offset, row=0, dest=0) %}
{% if count > 0 %}
    {{pos('LR7',row)}}
    LD.MULT R0 LR7 {{cr.tmp}} ; SET LR8 LR15 ; SET LR9 LR15 ;;
    ADDBI LRD8 4 ;;
    SET LR8 LR15 ; SET LR7 CR0 ;;
    SET LR4 LR8 ; SET LR5 LR9 {% if offset %}; INC LR7 {{offset}}{% endif %} ;;
{% if offset %}
    ADDB LRD4 LR7 ; SET LR7 CR0 ;;
{% endif %}
{% if dest %}
    INC LR7 {{dest}} ;;
    ADDB LRD8 LR7 ; SET LR7 CR0 ;;
{% endif %}
{% for j in range((count+7)//8) %}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{cr.full}}.H ; ACC.RESHAPE LRD4 LRD8 {{(8-count%8) if loop.last and count%8 else 0}} {% if not loop.first and not (loop.last and count%8) %}; ADDBI LRD4 8 ; ADDBI LRD8 8{% elif loop.last and count%8 and count>8 %}; ADDBI LRD4 {{count%8}} ; ADDBI LRD8 {{count%8}}{% endif %} ;;
{% endfor %}
{% endif %}
{% endmacro %}
{% macro activate() %}
{% if act_out0 == 'hardsigmoid' %}
    {{clamp_sigmoid(full)}}
{% elif act_out0 == 'hardswish' %}
    {{precise_swish(full)}}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR0 {% if not loop.first %}; INC LR0 1{% endif %} ;;
{% endfor %}
    SET LR0 CR0 ; DEC LR3 1 ;;
batch:
    SET LR9 CR0 ; SET LR10 CR0 ;;
channel:
    SET LR2 LR5 ; ADD LR11 LR5 {{cr.steps}} ;;
spatial:
    {{packed_dot('spatial',full)}}
    INC LR2 1 ;;
    {{activate()}}
{% if pack == 1 %}
    {% if out0_d2 % 2 %}BEQ LR2 LR11 last_single ;;{% endif %}
    ACTIVATE.QUANTIZE identity {{cr.plane}}.H {{cr.full}}.H {{cr.tmp}} LR0 ;;
    {{packed_dot('wide_second',full)}}
    INC LR2 1 ;;
    {{activate()}}
    SET LR7 CR0 ;;
    INC LR7 1 ; ACTIVATE.QUANTIZE identity {{cr.plane}}.H {{cr.full}}.H {{cr.tmp}} LR7 ;;
    SET LR6 LR9 ; SET LR12 LR5 ;;
    {{unpack(width,0)}}
    {{unpack(128-width,0,1,width)}}
    {{store(full)}}
    {{unpack(2*width-128,128-width,1)}}
    {{store(cr.plane ~ '.L')}}
    SET LR9 LR6 ; SET LR5 LR12 ;;
    {% if out0_d2 % 2 %}
    BEQ LR0 LR0 spatial_end ;;
last_single:
    {{pair(cr.plane ~ '.H')}}
    {% endif %}
{% else %}
    {% if out0_d2 > 1 and out0_d2 % pack == 1 %}
    BEQ LR2 LR11 tail_first ;;
    {% endif %}
    {{pair(cr.plane ~ ('.H' if out0_d2 == 1 else '.L'))}}
{% endif %}
{% if pack == 4 and out0_d2 > 2 %}
    {% if out0_d2 % 4 in [1,2] %}BEQ LR2 LR11 spatial_end ;; {% endif %}
    {{digits(0,full,cr.full ~ '.H',2)}}
    SET LR7 CR0 ; SET LR6 LR9 ; SET LR12 LR5 ;;
    {{unpack(2*width,2*width)}}
    INC LR7 2 ; ACTIVATE.QUANTIZE identity {{full}} {{cr.full}}.H {{cr.tmp}} LR7 ;;
    {{unpack(2*width,2*width,1)}}
    INC LR7 2 ; LD.MULT R0 LR7 {{cr.tmp}} ;;
    {{v('ADD',full,'',cr.full ~ '.H')}}
    {% if out0_d2 % 4 == 3 %}
    BEQ LR2 LR11 only_one ;;
    {% endif %}
    {{pair(cr.plane ~ '.L')}}
    {% if out0_d2 % 4 == 3 %}
    BEQ LR0 LR0 restore ;;
only_one:
    {{pair(cr.plane ~ '.H')}}
restore:
    {% endif %}
    SET LR9 LR6 ; SET LR5 LR12 ;;
{% endif %}
{% if pack > 1 and out0_d2 > 1 and out0_d2 % pack == 1 %}
    BEQ LR0 LR0 spatial_end ;;
tail_first:
    {{pair(cr.plane ~ '.H')}}
{% endif %}
spatial_end:
    BLT.S LR2 LR11 spatial ;;
    INC LR10 {{3*((k+127)//128)}} ; INC LR9 3 ;;
    BLT.S LR9 LR13 channel ;;
    ADD LR5 LR5 LR14 ; BLT.S LR3 {{cr.endout}} batch ;;
    HALT ;;
{#
{% macro taps(count, label, ds) %}
    # Keep the pixel's input chunk in R0 and stream one weight row ahead.
    LD.MULT R0 LR1 {{cr.in0}} ; SET LR8 CR0 ; SET LR7 CR0 ;;
    INC LR1 1 ; DEC LR8 1 {% if count > 2 %}; INC LR7 {{count-2}}{% endif %} ;;
{{label}}:
    MULT.RC.VE LR0 LR8 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR8 1 {% if count > 1 %}; BLT.S LR8 LR7 {{label}}{% endif %} ;;
{% endmacro %}
{% set reuse_pixel = act_out0 == 'hardswish' and k < 128 %}
{% set shorten_wide = reuse_pixel and k >= 16 %}
{% set retained = k * 3 // 5 %}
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
    ADD LR4 LR4 LR15 ;;
{% endif %}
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
    ADD LR2 LR2 LR14 ; INC LR10 1 ;;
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
#}
{% endif %}

{% macro taps2(count, label, ds) %}
    LD.MULT R0 LR1 {{cr.in0}} ; SET LR8 CR0 ; SET LR7 CR0 ;;
    INC LR1 1 ; DEC LR8 1 {% if count > 2 %}; INC LR7 {{count-2}}{% endif %} ;;
{{label}}:
    MULT.RC.VE LR0 LR8 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR8 1 {% if count > 1 %}; BLT.S LR8 LR7 {{label}}{% endif %} ;;
{% endmacro %}
{% macro group2(label, ds) %}
{{label}}:
{% for digit in range(2 if act_out0 == 'hardsigmoid' else 3) %}
    SET LR1 LR2 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% if k // 128 %}
chunk2_{{label}}_{{digit}}:
    {{taps2(128, 'tap2_'~label~digit, ds)}}
    INC LR6 1 ;;
    BLT.S LR6 {{cr.chunks}} chunk2_{{label}}_{{digit}} ;;
{% endif %}
{% if k % 128 %}
    {{taps2(k % 128, 'rem2_'~label~digit, ds)}}
{% endif %}
    DEC LR4 1 ;;
{% endfor %}
{% if act_out0 == 'hardsigmoid' %}
    ADD LR4 LR4 LR15 ;;
{% endif %}
{% if act_out0 == 'hardsigmoid' %}
    {{clamp_sigmoid(ds)}}
{% elif act_out0 == 'hardswish' %}
    {{precise_swish(ds)}}
{% else %}
    {{activation(label,ds)}}
{% endif %}
    ACTIVATE.QUANTIZE {{'identity' if act_out0 == 'hardswish' else 'generic'}} {{ds}} {{oq}} {{cr.out0}} LR3 ; INC LR3 1 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR9 CR0 ; DEC LR3 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR9 {% if not loop.first %}; INC LR9 1{% endif %} ;;
{% endfor %}
    SET LR10 CR0 ;;
pixel2:
    SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
{% if n // 128 %}
    {{group2('full2',full)}}
    BLT.S LR5 {{cr.blocks}} full2 ;;
{% endif %}
{% if n % 128 %}
    {{group2('tail2',cr.tail~'.L')}}
{% endif %}
    ADD LR2 LR2 LR14 ; INC LR10 1 ;;
    BLT.S LR10 {{cr.m}} pixel2 ;;
    HALT ;;
