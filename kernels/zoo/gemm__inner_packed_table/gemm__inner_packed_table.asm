{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.tail ~ ('.H' if in0_d2 <= 128 // in0_d3 else '.L') %}
{% macro v(op, ds, extra='', q=iq) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.{{op}} {{extra}} ;;
{% endmacro %}
{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}

{% macro gate(ds, sq, digits) %}
    // Keep the original FP32 sum as a sequence of row residuals.
    SET LR11 CR0 ; SET LR12 CR0 ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{sq}} {{cr.tmp}} LR11 ;;
    {% for i in range(digits - 1) %}
    LD.MULT R0 LR11 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{sq}} ; ACC.SUB ; INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{sq}} {{cr.tmp}} LR11 ;;
    {% endfor %}
    INC LR12 1 ; LD.MULT R0 LR12 {{cr.neg}} ;;
    {{v('ADD', ds, '; SET LR11 CR0 ; LD.MULT R0 LR11 ' ~ cr.tmp)}}
    {% for i in range(digits - 1) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{sq}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.tmp}} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE relu6 {{ds}} {{sq}} {{cr.tmp}} LR11 ;;
    LD.MULT.CYCLIC LR11 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 {{cr.sixth}} 0 LR0 {{ds}} {{sq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{sq}} {{cr.tmp}} LR11 ;;
    LD.MULT.CYCLIC LR11 {{cr.tmp}} LR0 ;;
    SET LR11 CR0 ; LD.MULT R0 LR11 {{cr.tmp}} ;;
    {% for i in range(digits - 1) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{sq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last %} ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.tmp}}{% endif %} ;;
    {% endfor %}
{% endmacro %}

{% macro packed_taps(label, count) %}
    // Keep the leading weight digits resident while streaming packed pixels.
    INC LR7 1 ; LD.MULT R1 LR7 {{cr.w}} ; SET LR6 CR0 ; SET LR12 LR15 ;;
    DEC LR12 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; SET LR11 LR1 ;;
    {% if count > 32 %}{{number('LR14', count - 2)}}{% endif %}
{{label}}:
    {% for i in range(count - 1 if count <= 32 else 1) %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; ADD LR1 LR1 {{cr.instep}} ; INC LR12 1 ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 {% if count > 32 %}; DEC LR14 1 ; BLT.S CR0 LR14 {{label}}{% endif %} ;;
    {% endfor %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR12 1 ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR7 1 ; LD.MULT R0 LR7 {{cr.w}} ; SET LR1 LR11 ;;
    SET LR6 CR0 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    DEC LR6 1 ;;
    {% if count > 32 %}{{number('LR14', count - 2)}}{% endif %}
{{label}}_low:
    {% for i in range(count - 1 if count <= 32 else 1) %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR6 1 ; ADD LR1 LR1 {{cr.instep}} ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 {% if count > 32 %}; DEC LR14 1 ; BLT.S CR0 LR14 {{label}}_low{% endif %} ;;
    {% endfor %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; ADD LR1 LR1 {{cr.instep}} ; INC LR7 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR9 CR0 ; DEC LR3 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR9 {% if not loop.first %}; INC LR9 1{% endif %} ;;
{% endfor %}
    {{number('LR9', in0_d0)}}
    {{number('LR15', 128)}}
batch:
    {{number('LR10', n)}}
    SET LR4 CR0 ;;
channel:
    SET LR5 LR2 ; SET LR8 {{cr.instep}} ;;
spatial_row:
    SET LR1 LR5 ; SET LR7 LR4 ; LD.MULT R0 LR4 {{cr.w}} ;;
    {% for i in range(3) %}
    {{v('ADD.FIRST' if loop.first else 'ADD', ds, '; INC LR7 1 ; LD.MULT R0 LR7 ' ~ cr.w)}}
    {% endfor %}
{% if (k - 1) // 128 %}
    {{number('LR13', (k - 1) // 128)}}
full_chunk:
    {{packed_taps('full_tap', 128)}}
    LD.MULT R0 LR7 {{cr.w}} ; DEC LR13 1 ; BNE LR13 CR1 full_chunk ;;
{% endif %}
    {{packed_taps('tail_tap', (k - 1) % 128 + 1)}}
{% if act_out0 == 'hardsigmoid' %}
    SET LR11 CR1 ;;
    LD.MULT R0 LR11 {{cr.neg}} ;;
    {{v('ADD', ds, '; ACTIVATE.QUANTIZE relu6 ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR0')}}
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    {{v('ADD.FIRST', ds, '; LD.MULT R0 LR11 ' ~ cr.neg)}}
    {{v('SUB', ds)}}
{% elif act_out0 == 'hardswish' and in0_d3 <= 128 // 8 %}
    BEQ {{oq}} {{cr.body}}.H fine_gate ;;
    {{gate(ds, cr.body ~ '.L', 6)}}
{% else %}
    LD.MULT R0 LR0 {{cr.neg}} ;;
    {{v('MAX', ds)}}
{% endif %}
{% set store = 'identity' if act_out0 == 'hardswish' and in0_d3 <= 128 // 8 else 'generic' %}
{% if in0_d2 > 128 // in0_d3 %}
    BEQ LR8 CR1 last_row ;;
    ACTIVATE.QUANTIZE {{store}} {{ds}} {{oq}} {{cr.out0}} LR3 ; INC LR3 1 ; INC LR5 1 ; DEC LR8 1 ; B spatial_row ;;
last_row:
{% endif %}
    ACTIVATE.QUANTIZE {{store}} {{cr.tail}}.H {{oq}} {{cr.out0}} LR3 ; INC LR3 1 ;;
{% if store == 'identity' %}
    B row_done ;;
fine_gate:
    {{gate(ds, cr.fine ~ '.L', 8)}}
    {% if in0_d2 > 128 // in0_d3 %}
    BEQ LR8 CR1 lut_last ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{oq}} {{cr.out0}} LR3 ; INC LR3 1 ; INC LR5 1 ; DEC LR8 1 ; B spatial_row ;;
lut_last:
    {% endif %}
    ACTIVATE.QUANTIZE identity {{cr.tail}}.H {{oq}} {{cr.out0}} LR3 ; INC LR3 1 ;;
row_done:
{% endif %}
    SET LR4 LR7 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    ADD LR2 LR2 {{cr.pitch}} ; DEC LR9 1 ; BNE LR9 CR1 batch ;;
    NOP ;;
    NOP ;;
    NOP ;;
    HALT ;;
