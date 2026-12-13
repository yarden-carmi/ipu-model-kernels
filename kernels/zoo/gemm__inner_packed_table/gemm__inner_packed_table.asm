{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set single_row = in0_d2 <= 128 // in0_d3 %}
{% set ds = cr.tail ~ ('.H' if single_row else '.L') %}
{% macro v(op, extra='', q=iq) %}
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

{% macro gate(sq, digits) %}
    // Form x * clamp(x + 3, 0, 6) / 6, retaining residuals of x.
    SET LR11 CR1 ; SET LR12 CR0 ;;
    {{v('MAX', '; INC LR12 9 ; LD.MULT R0 LR12 ' ~ cr.neg ~ ' ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ sq ~ ' ' ~ cr.tmp ~ ' LR0')}}
    {{v('ADD', '; LD.MULT.CYCLIC LR0 ' ~ cr.tmp ~ ' LR0 ; ACTIVATE.QUANTIZE relu6 ' ~ ds ~ ' ' ~ sq ~ ' ' ~ cr.tmp ~ ' LR11')}}
    {{v('SUB')}}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{sq}} ; ACC.SUB ; INC LR11 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{sq}} {{cr.tmp}} LR11 ;;
{% for i in range(2, digits) %}
    LD.MULT R0 LR11 {{cr.tmp}} ;;
    {{v('SUB', '; INC LR11 1 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ sq ~ ' ' ~ cr.tmp ~ ' LR11', sq)}}
{% endfor %}
    DEC LR11 {{digits - 1}} ; LD.MULT.CYCLIC LR11 {{cr.tmp}} LR0 ;;
    MULT.RC.VE LR0 {{cr.sixth}} 0 LR0 {{ds}} {{sq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{sq}} {{cr.tmp}} LR11 ;;
    LD.MULT.CYCLIC LR11 {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR0 {{cr.tmp}} ;;
{% for i in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{sq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last %} ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.tmp}}{% endif %} ;;
{% endfor %}
    INC LR12 3 ; LD.MULT R0 LR12 {{cr.neg}} ;;
    {{v('ADD')}}
    {{v('SUB', '; INC LR12 1 ; LD.MULT R0 LR12 ' ~ cr.neg)}}
    MULT.EE LR0 {{cr.epsilon}} 0 LR0 {{ds}} {{iq}} ; ACC.SUB ; B swish_store ;;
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
    {{v('ADD.FIRST' if loop.first else 'ADD', '; INC LR7 1 ; LD.MULT R0 LR7 ' ~ cr.w)}}
{% endfor %}
{% set chunks = (k - 1) // 128 %}
{% if chunks %}
    {{number('LR13', chunks)}}
full_chunk:
    {{taps('full_tap', 128, '; DEC LR13 1 ; BEQ LR13 CR1 tail_load')}}
    LD.MULT R0 LR7 {{cr.w}} ; B full_chunk ;;
tail_load:
    LD.MULT R0 LR7 {{cr.w}} ;;
{% endif %}
    {{taps('tail_tap', (k - 1) % 128 + 1)}}
    LD.MULT R0 LR0 {{cr.neg}} ;;
{% if act_out0 == 'hardsigmoid' %}
    {{v('ADD', '; ACTIVATE.QUANTIZE relu6 ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR0')}}
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    {{v('ADD.FIRST', '; LD.MULT R0 LR0 ' ~ cr.neg)}}
    {{v('SUB')}}
{% elif act_out0 == 'hardswish' %}
    BEQ {{oq}} {{cr.body}}.H swish_wide ;;
    {{gate(iq, 2)}}
swish_wide:
    {{gate(cr.body ~ '.L', 4)}}
swish_store:
{% else %}
    {{v('MAX')}}
{% endif %}
    {% set store = 'identity' if act_out0 == 'hardswish' else 'generic' %}
    {% if not single_row %}
    BEQ LR8 CR1 last_row ;;
    ACTIVATE.QUANTIZE {{store}} {{ds}} {{oq}} {{cr.out0}} LR3 ; INC LR3 1 ; INC LR5 1 ; DEC LR8 1 ; B spatial_row ;;
last_row:
    {% endif %}
    ACTIVATE.QUANTIZE {{store}} {{cr.tail}}.H {{oq}} {{cr.out0}} LR3 ; INC LR3 1 ;;
    SET LR4 LR7 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    ADD LR2 LR2 {{cr.pitch}} ; DEC LR9 1 ; BNE LR9 CR1 batch ;;
    HALT ;;
