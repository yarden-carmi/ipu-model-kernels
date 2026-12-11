{% set chunks = (s0_k + 127) // 128 %}
{% set full = cr.full ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set rq = cr.qf_in1 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set aligned = in1_d1 * in1_d2 % 128 == 0 and in1_d0 * in1_d1 % 128 == 0 %}
{% set width = cr.width ~ '.L' %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for bit in range(value.bit_length()-1, -1, -1) %}
    {% if not loop.first %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
    {% if value // (2**bit) % 2 %}INC {{ reg }} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro save(ds, act=act_out0 | default('identity')) %}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ oq }} {{ cr.out0 }} LR6 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR3 CR0 ;;
    INC LR2 128 ; INC LR3 128 ; SET LR4 CR0 ;;
    INC LR3 128 ; SET LR6 CR0 ;;
    INC LR3 128 ;;
    SET LR9 LR13 ;;
    SET LR12 CR0 ;;
batch:
    SET LR8 LR14 ; SET LR10 CR0 ; SET LR7 CR0 ;;
    INC LR12 {{out0_d0}} ;;
    SUB LR12 LR12 LR9 ;;
{% if not aligned %}
    {{ number('LR15', in1_d1 * in1_d2) }}
{% endif %}
item:
    SET LR5 {{ cr.minusone }}.L ; SET LR11 CR0 ; SET LR13 LR12 ;;
{% if aligned %}
res_pixel:
    BLE.S LR13 {{ width }} res_ready ;;
    DEC LR13 128 ; INC LR11 1 ; B res_pixel ;;
res_ready:
    INC LR13 128 ;;
{% else %}
    SET LR11 LR12 ;;
{% endif %}
{% for c in range(chunks) %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR{{ c }} ;;
    INC LR4 1 ;;
{% endfor %}
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ;;
channel:
    BNE LR7 CR0 dot ;;
    LD.MULT R1 LR10 {{ cr.b }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; INC LR10 1 ;;
dot:
{% if not aligned %}
    SET LR3 CR0 ; SET LR13 LR11 ;;
plane:
    BLT.S LR13 LR15 res_row ;;
    SUB LR13 LR13 LR15 ; ADD LR3 LR3 {{ cr.width }}.H ; B plane ;;
res_row:
    BLE.S LR13 {{ width }} res_load ;;
    DEC LR13 128 ; INC LR3 1 ; B res_row ;;
res_load:
    INC LR13 128 ; LD.MULT R1 LR3 {{ cr.in1 }} ;;
    {% if chunks == 4 %}{{ number('LR3', 384) }}{% endif %}
{% endif %}
{% for c in range(chunks) %}
    MULT.RC.VV LR{{ c }} R0 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR7 {{ full }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }}{% elif aligned %} ; LD.MULT R1 LR11 {{ cr.in1 }}{% endif %} ;;
{% endfor %}
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ rq }} ; AGG.SUM LR7 {{ cr.minusone }}.H ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ; {% if aligned %}ADD LR11 LR11 {{ cr.width }}.H{% else %}ADD LR11 LR11 {{ cr.weight_end }}.H{% endif %} ; BLT.S LR7 {{ width }} next_channel ;;
    {{ save(full) }}
    INC LR6 1 ; SET LR7 CR0 ; BLT.S LR5 {{ cr.weight_end }}.L channel ;;
    B next_item ;;
next_channel:
    INC LR7 1 ; BLT.S LR5 {{ cr.weight_end }}.L dot ;;
next_item:
    INC LR12 {{in1_d0}} ; DEC LR8 1 ; BNE LR8 CR1 item ;;
{% if out0_d1 * out0_d2 % 128 %}
    {{ save(cr.tail ~ '.H') }}
    INC LR6 1 ;;
{% endif %}
{% if out0_d1 < 1024 %}
    SET LR12 {{ cr.gap }} ;;
{% if (1024 * out0_d2 + 127) // 128 > (out0_d1 * out0_d2 + 127) // 128 %}
    DEC LR6 1 ;;
pad:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ oq }} {{ cr.out0 }} LR6 ; INC LR6 1 ; DEC LR12 1 ; BNE LR12 CR1 pad ;;
    INC LR6 1 ;;
{% endif %}
{% endif %}
    SET LR12 CR0 ; DEC LR9 1 ; BNE LR9 CR1 batch ;;
    HALT ;;
