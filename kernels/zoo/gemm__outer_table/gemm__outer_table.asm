{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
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

{% macro taps(label, count, branch='') %}
    // Retain the first two weight digits in R0/R1 and stream spatial rows.
    INC LR7 1 ; LD.MULT R1 LR7 {{cr.w}} ; SET LR6 CR0 ; SET LR12 LR15 ;;
    DEC LR12 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; SET LR11 LR1 ;;
{% if count > 1 %}
    {{number('LR14', count - 2)}}
{{label}}:
    MULT.RC.VE LR0 LR6 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; ADD LR1 LR1 {{cr.instep}} ; INC LR12 1 ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR6 1 ; DEC LR14 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; BLT.S CR0 LR14 {{label}} ;;
{% endif %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR12 1 ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR7 1 ; LD.MULT R0 LR7 {{cr.w}} ; SET LR1 LR11 ;;
    SET LR6 CR0 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    DEC LR6 1 ;;
{% if count > 1 %}
    {{number('LR14', count - 3 if count > 2 else 0)}}
{{label}}_residual:
    MULT.RC.VE LR0 LR6 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR6 1 ; ADD LR1 LR1 {{cr.instep}} ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 {% if count > 2 %}; BLT.S LR6 LR14 {{label}}_residual{% endif %} ;;
{% endif %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR6 1 ; ADD LR1 LR1 {{cr.instep}} ;;
    INC LR7 1 {{branch}} ;;
{% endmacro %}

{% macro gate(ds, sq, digits) %}
    // Form x * clamp(x + 3, 0, 6) / 6, retaining residuals of x.
    SET LR11 CR1 ; SET LR12 CR0 ;;
    {{v('MAX', ds, '; INC LR12 9 ; LD.MULT R0 LR12 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ sq ~ ' ' ~ cr.tmp ~ ' LR0')}}
    {{v('ADD', ds, '; LD.MULT.CYCLIC LR0 ' ~ cr.tmp ~ ' LR0 ; ACTIVATE.QUANTIZE relu6 ' ~ ds ~ ' ' ~ sq ~ ' ' ~ cr.tmp ~ ' LR11')}}
    {{v('SUB', ds)}}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{sq}} ; ACC.SUB ; INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{sq}} {{cr.tmp}} LR11 ;;
{% for i in range(2, digits) %}
    LD.MULT R0 LR11 {{cr.tmp}} ;;
    {{v('SUB', ds, '; INC LR11 1 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ sq ~ ' ' ~ cr.tmp ~ ' LR11', sq)}}
{% endfor %}
    DEC LR11 {{digits - 1}} ; LD.MULT.CYCLIC LR11 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 {{cr.sixth}} 0 LR0 {{ds}} {{sq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{sq}} {{cr.tmp}} LR11 ;;
    LD.MULT.CYCLIC LR11 {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR0 {{cr.tmp}} ;;
{% for i in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{sq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last %} ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.tmp}}{% endif %} ;;
{% endfor %}
    INC LR12 3 ; LD.MULT R0 LR12 {{cr.neg}} ;;
    {{v('ADD', ds)}}
    {{v('SUB', ds, '; INC LR12 1 ; LD.MULT R0 LR12 ' ~ cr.neg)}}
    MULT.EE LR0 {{cr.epsilon}} 0 LR0 {{ds}} {{iq}} ; ACC.SUB ;;
{% endmacro %}

{% macro walk(count, label, ds) %}
    LD.MULT R0 LR1 {{cr.in0}} ; SET LR8 CR0 ;;
    INC LR1 1 ; DEC LR8 1 ;;
{% if count <= 32 %}
    {% for i in range(count) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR8 1 ;;
    {% endfor %}
{% else %}
    {{number('LR7', count - 2)}}
{{label}}:
    MULT.RC.VE LR0 LR8 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR8 1 ; BLT.S LR8 LR7 {{label}} ;;
{% endif %}
{% endmacro %}
{% macro tile(label, ds) %}
{{label}}:
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% for digit in range(3 if act_out0 == 'hardswish' else 2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}} ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; SET LR1 LR2 ;;
    {% if k // 128 %}
    {{number('LR13', k // 128)}}
chunk_{{label}}_{{digit}}:
    {{walk(128, 'tap_' ~ label ~ digit, ds)}}
    DEC LR13 1 ; BNE LR13 CR1 chunk_{{label}}_{{digit}} ;;
    {% endif %}
    {% if k % 128 %}
    {{walk(k % 128, 'rem_' ~ label ~ digit, ds)}}
    {% endif %}
{% endfor %}
    LD.MULT R0 LR0 {{cr.neg}} ;;
{% if act_out0 == 'hardsigmoid' %}
    {{v('ADD', ds, '; ACTIVATE.QUANTIZE relu6 ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR0')}}
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    {{v('ADD.FIRST', ds, '; LD.MULT R0 LR0 ' ~ cr.neg)}}
    {{v('SUB', ds)}}
{% elif act_out0 == 'hardswish' %}
    BEQ {{oq}} {{cr.body}}.H wide_{{label}} ;;
    {{gate(ds, iq, 2)}}
    B store_{{label}} ;;
wide_{{label}}:
    {{gate(ds, cr.body ~ '.L', 4)}}
{% else %}
    {{v('MAX', ds)}}
{% endif %}
store_{{label}}:
    ACTIVATE.QUANTIZE {{'identity' if act_out0 == 'hardswish' else 'generic'}} {{ds}} {{oq}} {{cr.out0}} LR3 ; INC LR3 1 ; INC LR10 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR9 CR0 ; DEC LR3 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR9 {% if not loop.first %}; INC LR9 1{% endif %} ;;
{% endfor %}
    SET LR9 CR0 ;;
pixel:
    SET LR4 CR0 ; SET LR10 CR0 ;;
{% if n // 128 %}
    {{tile('full_tile', cr.tail ~ '.H')}}
    {% if n // 128 > 1 %}
    {{number('LR11', n // 128)}}
    BLT.S LR10 LR11 full_tile ;;
    {% endif %}
{% endif %}
{% if n % 128 %}
    {{tile('tail_tile', cr.tail ~ '.L')}}
{% endif %}
    ADD LR2 LR2 {{cr.instep}} ; INC LR9 1 ; BLT.S LR9 {{cr.pitch}} pixel ;;
    NOP ;;
    NOP ;;
    NOP ;;
    HALT ;;
