{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.store_ds ~ '.L' %}
{% set pk = 4 if in0_d3 <= 32 else 1 %}
{% set op = 4 if n <= 128 and out0_d3 <= 32 and out0_d2 % 4 == 0 else 1 %}
{% set nt = (n * op + 127) // 128 %}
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
{% macro taps(slot, label) %}
    ADD LR12 LR3 LR4 ; SET LR11 LR2 ; SET LR7 {{cr.taps_neg}}.L ; LD.MULT.CYCLIC LR6 {{cr.w}} LR0 ;;
    {% if slot %}INC LR12 {{slot * in0_d3}} ;;{% endif %}
    LD.MULT R0 LR11 {{cr.in0}} ;;
{{label}}:
    {% for i in range(2) %}
    {{mac('LR12', extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1')}}
    {% endfor %}
    {{mac('LR12', extra='; LD.MULT.CYCLIC LR6 ' ~ cr.w ~ ' LR0 ; INC LR6 1' ~ (' ; BEQ LR7 CR0 ' ~ label ~ '_last' if k > 1 else ''))}}
    {% if k > 1 %}
    {{mac('LR12', extra='; ADD LR11 LR11 ' ~ cr.pitch ~ ' ; INC LR7 1')}}
    LD.MULT R0 LR11 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR6 {{cr.w}} LR0 ; INC LR6 1 ; B {{label}} ;;
{{label}}_last:
    {% endif %}
    {{mac('LR12', extra='; INC LR6 1')}}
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
    BEQ {{oq}} {{cr.taps_neg}}.H gate_{{'tail' if sd.endswith('.H') else 'full'}} ;;
{% endif %}
    ACTIVATE.QUANTIZE generic {{sd}} {{oq}} {{cr.out0}} LR14 ; INC LR14 1 ;;
{% if act_out0 == 'hardswish' %}
    B stored_{{'tail' if sd.endswith('.H') else 'full'}} ;;
gate_{{'tail' if sd.endswith('.H') else 'full'}}:
    {{fine_gate()}}
    ACTIVATE.QUANTIZE identity {{sd}} {{oq}} {{cr.out0}} LR14 ; INC LR14 1 ;;
stored_{{'tail' if sd.endswith('.H') else 'full'}}:
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    SET LR7 CR0 ;;
    DEC LR7 1 ; DEC LR14 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR7 ; INC LR7 1 ;;
{% endfor %}
batch:
    SET LR9 LR15 ; SET LR3 CR0 ;;
    {{neg('LR10', out0_d3)}}
x:
    SET LR2 LR9 ; SET LR4 CR0 ; SET LR1 {{cr.groups_neg}} ;;
y:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR5 1 ;;
    {{neg('LR8', nt)}}
tile:
    LD.MULT.CYCLIC LR5 {{cr.b}} LR0 ; INC LR5 1 ;;
{% for i in range(3) %}
    {{mac('CR1', 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD', '; LD.MULT.CYCLIC LR5 ' ~ cr.b ~ ' LR0 ; INC LR5 1' if not loop.last else '')}}
{% endfor %}
{% for slot in range(op) %}
    {% if op > 1 %}
    {% set first = slot * n // 128 %}
    {% set last = ((slot + 1) * n - 1) // 128 %}
    {% if first > 0 %}
    SET LR7 CR0 ;;
    DEC LR7 {{nt - first}} ;;
    BLT.S LR8 LR7 skip_slot{{slot}} ;;
    {% endif %}
    {% if last < nt - 1 %}
    SET LR7 CR0 ;;
    DEC LR7 {{nt - last}} ;;
    BLT.S LR7 LR8 skip_slot{{slot}} ;;
    {% endif %}
    {% endif %}
    {{taps(slot, 'tap' ~ slot)}}
    {% if op > 1 %}
skip_slot{{slot}}:
    {% endif %}
{% endfor %}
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
{% if nt > 1 %}
    INC LR8 1 ;;
    BEQ LR8 CR0 last_tile ;;
    {{store(ds)}}
    B tile ;;
last_tile:
{% endif %}
    {{store(cr.store_ds ~ '.H')}}
{% if op == pk %}
    {% set step = (in0_d3 + 127) // 128 if pk == 1 else 1 %}
    {% for i in range((step + 254) // 255) %}
    INC LR2 {{[step - i * 255, 255] | min}} ;;
    {% endfor %}
    INC LR1 1 ;;
    BLT.S LR1 CR0 y ;;
{% else %}
    INC LR4 {{in0_d3}} ; INC LR1 1 ;;
    {% if pk * in0_d3 == 128 %}
    INC.MODP2 LR4 CR0 7 ;;
    BNE LR4 CR0 y_step ;;
    {% else %}
    SET LR7 CR0 ;; INC LR7 {{pk * in0_d3}} ;;
    BNE LR4 LR7 y_step ;;
    {% endif %}
    SET LR4 CR0 ; INC LR2 1 ;;
y_step:
    BLT.S LR1 CR0 y ;;
{% endif %}
    INC.MODP2 LR3 CR1 7 ; INC LR10 1 ;;
{% if in0_d3 > 128 %}
    BNE LR3 CR0 x_step ;;
    INC LR9 1 ;;
x_step:
{% endif %}
    BLT.S LR10 CR0 x ;;
    ADD LR15 LR15 {{cr.batch_rows}} ; INC LR13 1 ;;
    BLT.S LR13 CR0 batch ;;
    HALT ;;
