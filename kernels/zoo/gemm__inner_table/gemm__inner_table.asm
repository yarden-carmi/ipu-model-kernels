{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.out_ds ~ '.L' %}
{% set tail = cr.out_ds ~ '.H' %}
{% macro chunk(label, count) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR8 CR0 ;;
{% if count > 1 %}
{{ label }}:
    MULT.RC.VE LR0 LR8 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ;;
    INC LR8 1 ; BLT.S LR8 LR7 {{ label }} ;;
{% endif %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
{% for i in range(5) %}
    {% if i %}INC LR0 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR12 CR0 ;;
row:
    SET LR4 CR0 ; SET LR9 CR0 ;;
channel:
    LD.MULT R0 LR4 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ;;
    SET LR2 LR12 ;;
{% set chunks = (k + 127) // 128 %}
{% if chunks > 1 %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 {{ chunks - 1 }} ; INC LR7 126 ;;
full_chunk:
    {{ chunk('full_tap', 128) }}
    DEC LR6 1 ;;
    BNE LR6 CR0 full_chunk ;;
{% endif %}
    SET LR7 CR0 ;;
    INC LR7 {{ [0, (k - 1) % 128 - 1] | max }} ;;
    {{ chunk('tail_tap', (k - 1) % 128 + 1) }}
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.MAX ; INC LR9 1 ;;
    BEQ LR9 {{ cr.tiles }} store_tail ;;
    ACTIVATE.QUANTIZE generic {{ full }} {{ oq }} {{ cr.out0 }} LR11 ; INC LR11 1 ; B channel ;;
store_tail:
    ACTIVATE.QUANTIZE generic {{ tail }} {{ oq }} {{ cr.out0 }} LR11 ; INC LR11 1 ;;
    SET LR12 LR2 ; DEC LR1 1 ;;
    BNE LR1 CR0 row ;;
    HALT ;;
