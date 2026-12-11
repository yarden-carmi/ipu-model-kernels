{% set ds = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set sq = cr.full ~ '.H' %}
{% set chunks = (k + 127) // 128 %}
{% macro vec(op, q=iq, scalar='CR1', reg='LR0') -%}
    MULT.VE {{ reg }} {{ scalar }} 0 LR0 {{ ds }} {{ q }} ; {{ op }}
{%- endmacro %}
{% macro save(fn, q, dst, row, width=ds) -%}
    ACTIVATE.QUANTIZE {{ fn }} {{ width }} {{ q }} {{ dst }} {{ row }}
{%- endmacro %}
{% macro mac() -%}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD
{%- endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    SET LR11 CR0 ; SET LR14 CR0 ; SET LR2 CR0 ;;
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    INC LR1 2 ; INC LR4 1 ;;
{% if chunks == 1 and k > 1 %}
    SET LR13 CR0 ;;
{% if k > 3 %}
    INC LR13 {{ k - 3 }} ;;
{% elif k == 2 %}
    DEC LR13 1 ;;
{% endif %}
{% endif %}
batch:
    SET LR5 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ;;
channel:
    SET LR6 CR0 ;;
row:
    {# One packed spatial row stays in R_ACC for the whole dot product. #}
    SET LR7 LR11 ; LD.MULT R0 LR7 {{ cr.b }} ;;
    {{ vec('ACC.ADD.FIRST') }} ; LD.MULT R0 LR7 {{ cr.b }} ; INC LR7 1 ;;
    {{ vec('ACC.ADD') }} ; LD.MULT R0 LR7 {{ cr.b }} ; INC LR7 1 ;;
    {{ vec('ACC.ADD') }} ; SET LR7 LR14 {% if chunks == 1 %}; LD.MULT R0 LR7 {{ cr.w }} ; SET LR8 CR0{% endif %} ;;
{% for component in range(2) %}
{% for chunk in range(chunks) %}
{% set count = [128, k - chunk * 128] | min %}
{% if chunks == 1 %}
    ADD LR12 LR2 LR6 ; {% if count > 1 %}DEC LR8 1 ;{% endif %} LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
{% else %}
    LD.MULT R0 LR7 {{ cr.w }} ; SET LR8 CR0 ; ADD LR12 LR2 LR6 ;;
    SET LR13 CR0 ;;
{% if chunk %}
    SET LR8 {{ cr.pitch }} ;;
{% for bit in range(7) %}
    ADD LR8 LR8 LR8 ;;
{% endfor %}
    ADD LR12 LR12 LR8 ; SET LR8 CR0 ;;
{% endif %}
{% if count > 1 %}
    DEC LR8 1 ;;
{% if count > 3 %}
    INC LR13 {{ count - 3 }} ;;
{% elif count == 2 %}
    DEC LR13 1 ;;
{% endif %}
{% endif %}
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
{% endif %}
{% if count > 1 %}
tap_{{component}}_{{chunk}}:
    {{ mac() }} ; ADD LR12 LR12 {{ cr.pitch }} ; INC LR8 1 ; LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ; BLT.S LR8 LR13 tap_{{component}}_{{chunk}} ;;
{% endif %}
    {% if count > 1 %}INC LR8 1 ;{% endif %} {{ mac() }} ; INC LR7 1 {% if chunks == 1 and component == 0 %}; LD.MULT R0 LR7 {{ cr.w }}{% endif %} ;;
{% if chunks == 1 and component == 0 and count > 1 %}
    SET LR8 CR0 ;;
{% endif %}
{% endfor %}
{% endfor %}
{% if act_out0 == 'hardswish' %}
{% macro hswish(sq) %}
    {# Split x before forming its bounded gate. #}
    {{ save('identity', sq, cr.tmp, 'LR0') }} ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    {{ vec('ACC.SUB', sq) }} ; {{ save('identity', sq, cr.tmp, 'LR4') }} ;;
    {{ vec('ACC.ADD', sq) }} ; LD.MULT R0 LR4 {{ cr.neg }} ;;
    {{ vec('ACC.ADD') }} ; {{ save('relu6', sq, cr.tmp, 'LR1') }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD ; {{ save('identity', sq, cr.tmp, 'LR0') }} ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    {{ vec('ACC.ADD.FIRST', sq, cr.sixth) }} ; INC LR6 1 ;;
{% endmacro %}
    BEQ {{ iq }} {{ cr.tail }}.H wide_gate ;;
    {{ hswish(sq) }}
    B store_row ;;
wide_gate:
    {{ hswish(cr.spatial ~ '.H') }}
store_row:
{% elif act_out0 == 'hardsigmoid' %}
    LD.MULT R0 LR4 {{ cr.neg }} ;;
    {{ vec('ACC.ADD') }} ; {{ save('relu6', iq, cr.tmp, 'LR0') }} ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    {{ vec('ACC.ADD.FIRST', iq, cr.sixth) }} ;;
{% endif %}
{% if act_out0 != 'hardswish' %}
    INC LR6 1 ;;
{% endif %}
{% if out0_d2 % [1, 128 // out0_d3] | max and out0_d2 > [1, 128 // out0_d3] | max %}
    BEQ LR6 LR10 tail ;;
    {{ save('generic' if act_out0 == 'silu' else 'identity', oq, cr.out0, 'LR3', cr.spatial ~ '.L') }} ; B advance ;;
tail:
    {{ save('generic' if act_out0 == 'silu' else 'identity', oq, cr.out0, 'LR3', cr.tail ~ '.L') }} ;;
advance:
{% else %}
    {{ save('generic' if act_out0 == 'silu' else 'identity', oq, cr.out0, 'LR3', cr.spatial ~ '.L') }} ;;
{% endif %}
    INC LR3 1 ; BLT.S LR6 LR10 row ;;
    INC LR5 1 ; INC LR11 3 ;;
    INC LR14 {{ 2 * chunks }} ; BLT.S LR5 LR9 channel ;;
    DEC LR15 1 ;;
    BEQ LR15 CR0 done ;;
{% set stride = in0_d1 * ((in0_d2 + [in0_d2, [1,128//in0_d3]|max]|min - 1) // ([in0_d2, [1,128//in0_d3]|max]|min)) * ((in0_d3+127)//128) %}
    SET LR7 CR0 ;;
{% for bit in range(30, -1, -1) if stride >= 2 ** bit %}
    ADD LR7 LR7 LR7 ;;
{% if stride // (2 ** bit) % 2 %}
    INC LR7 1 ;;
{% endif %}
{% endfor %}
    ADD LR2 LR2 LR7 ; B batch ;;
done:
    HALT ;;
