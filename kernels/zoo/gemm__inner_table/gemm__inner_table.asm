{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.store_ds ~ '.L' %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% macro neg(reg, val) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(val.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (val // 2**bit) % 2 %}DEC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro mac(scalar, acc='ACC.ADD', extra='') %}
    MULT.RC.VE LR0 {{scalar}} 0 LR0 {{ds}} {{iq}} ; {{acc}} {{extra}} ;;
{% endmacro %}
{% macro taps() %}
    SET LR9 LR2 ;;
    {% if k > 128 %}
    {{neg('LR12', (k-1)//128)}}
tap_block:
    {{digit_block(128, 'full')}}
    SET LR9 LR11 ; INC LR12 1 ;;
    BLT.S LR12 CR0 tap_block ;;
    {% endif %}
    {{digit_block((k-1)%128+1, 'tail')}}
{% endmacro %}
{% macro digit_block(width, label) %}
    LD.MULT R0 LR6 {{cr.w}} ; SET LR7 CR0 ; SET LR11 LR9 ;;
    {% for digit in range(4) %}
    {% set walk = label ~ '_' ~ digit %}
    LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ; INC LR6 1 ; DEC LR7 1 ;;
    {% if width > 1 %}
lane_{{walk}}:
    MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; ADD LR11 LR11 {{cr.pitch}} ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ; INC LR7 1 ; BLT.S LR7 {{cr.tap_limits}}{{'.H' if label == 'full' else '.L'}} lane_{{walk}} ;;
    {% endif %}
    {% if loop.last %}
    {{mac('LR7', extra='; ADD LR11 LR11 ' ~ cr.pitch ~ ' ; INC LR7 1')}}
    {% else %}
    {{mac('LR7', extra='; SET LR11 LR9 ; INC LR7 1 ; LD.MULT R0 LR6 ' ~ cr.w)}}
    SET LR7 CR0 ;;
    {% endif %}
    {% endfor %}
{% endmacro %}
{# Polynomial gate for formats that resolve the LUT's zero bin. #}
{% macro fine_gate() %}
    SET LR7 CR0 ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR7 ;;
    {% for i in range(2) %}
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
    {{mac('CR1', 'ACC.SUB', '; INC LR7 1 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR7')}}
    {% endfor %}
    {# Reconstruct -x, then clamp it to form 3 - max(-x, -3). #}
    SET LR7 CR0 ;;
    {% for i in range(3) %}
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
    {{mac('CR1', 'ACC.SUB.FIRST' if loop.first else 'ACC.SUB', '; INC LR7 1')}}
    {% endfor %}
    LD.MULT R0 LR0 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR7 ;;
    {% for i in range(2) %}
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
    {{mac('CR1', 'ACC.SUB', '; INC LR7 1 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR7')}}
    {% endfor %}
    DEC LR7 2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.SUB.FIRST ;;
    {% for i in range(3) %}
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
    {{mac('CR1', 'ACC.SUB', '; INC LR7 1')}}
    {% endfor %}
    DEC LR7 3 ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR7 ;;
    {% for i in range(2) %}
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
    {{mac('CR1', 'ACC.SUB', '; INC LR7 1 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR7')}}
    {% endfor %}
    DEC LR7 2 ;;
    {% for g in range(3) %}
    LD.MULT R0 LR7 {{cr.tmp}} ;;
    SET LR11 CR0 ;;
    {% for i in range(3) %}
    LD.MULT.CYCLIC LR11 {{cr.tmp}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{iq}} ; ACC.ADD{{'.FIRST' if g == 0 and i == 0 else ''}} ; INC LR11 1 ;;
    {% endfor %}
    INC LR7 1 ;;
    {% endfor %}
    SET LR11 CR1 ;;
    INC LR11 2 ; LD.MULT.CYCLIC LR11 {{cr.neg}} LR0 ;;
    {{mac('CR1', 'ACC.SUB')}}
    SET LR7 CR0 ; SET LR11 CR1 ;;
    ACTIVATE.QUANTIZE identity {{ds}} {{iq}} {{cr.tmp}} LR7 ; INC LR11 1 ;;
    {% for i in range(2) %}
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
    {{mac('CR1', 'ACC.SUB', '; INC LR7 1 ; ACTIVATE.QUANTIZE identity ' ~ ds ~ ' ' ~ iq ~ ' ' ~ cr.tmp ~ ' LR7')}}
    {% endfor %}
    LD.MULT R0 LR11 {{cr.neg}} ; SET LR7 CR0 ;;
    {% for i in range(3) %}
    LD.MULT.CYCLIC LR7 {{cr.tmp}} LR0 ;;
    {{mac('LR0', 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD', '; INC LR7 1')}}
    {% endfor %}
{% endmacro %}
{% macro store(sd) %}
{% if act_out0 == 'hardswish' %}
    {{fine_gate()}}
    ACTIVATE.QUANTIZE identity {{sd}} {{oq}} {{cr.out0}} LR14 ; INC LR14 1 ;;
{% else %}
    ACTIVATE.QUANTIZE generic {{sd}} {{oq}} {{cr.out0}} LR14 ; INC LR14 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    SET LR7 CR0 ;;
    DEC LR7 1 ; DEC LR14 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR7 ; INC LR7 1 ;;
{% endfor %}
batch:
    SET LR4 CR0 ; SET LR3 CR0 ;;
    {{neg('LR8', n)}}
channel:
    SET LR2 LR15 ; SET LR1 {{cr.groups_neg}} ;;
y:
    {{neg('LR10', chunks)}}
chunk:
    SET LR5 LR3 ; SET LR6 LR4 ; LD.MULT.CYCLIC LR5 {{cr.b}} LR0 ;;
{% for i in range(3) %}
    {{mac('CR1', 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD', '; LD.MULT.CYCLIC LR5 ' ~ cr.b ~ ' LR0 ; INC LR5 1' if not loop.last else '')}}
{% endfor %}
    {{taps()}}
    LD.MULT R0 LR0 {{cr.neg}} ; SET LR7 CR1 ;;
{% if act_out0 == 'hardsigmoid' %}
    LD.MULT R0 LR7 {{cr.neg}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ds}} {{iq}} {{cr.tmp}} LR0 ;;
    LD.MULT R0 LR0 {{cr.tmp}} ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{cr.neg}} LR0 ;;
    {{mac('CR1', 'ACC.SUB')}}
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.MAX ;;
{% endif %}
    INC LR2 1 ; INC LR10 1 ;;
{% if chunks > 1 %}
    BEQ LR10 CR0 last_chunk ;;
    {{store(ds)}}
    B chunk ;;
last_chunk:
{% endif %}
    {{store(cr.store_ds ~ '.H')}}
    INC LR1 1 ;;
    BLT.S LR1 CR0 y ;;
    SET LR4 LR6 ; INC LR3 3 ; INC LR8 1 ;;
    BLT.S LR8 CR0 channel ;;
    ADD LR15 LR15 {{cr.batch_rows}} ; INC LR13 1 ;;
    BLT.S LR13 CR0 batch ;;
    HALT ;;
