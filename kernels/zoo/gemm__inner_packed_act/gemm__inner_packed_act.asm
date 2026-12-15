{% if m == 1 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    DEC LR5 1 ; SET LR8 CR0 ;;
single_channel:
    SET LR4 LR15 ; SET LR2 CR0 ; SET LR7 CR0 ;;
    DEC LR4 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
single_tap:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; BLT.S LR7 {{ cr.k_last }} single_tap ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR15 LR15 {{ cr.coeff_pitch }} ; INC LR8 1 ; BLT.S LR8 {{ cr.channel_last }} single_channel ;;
    HALT ;;
{% elif (128 // in0_d3) * in0_d3 == 112 and m >= 896 %}
{% macro bias_init() %}
    SET LR4 LR15 ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endmacro %}
{% macro segment(id, start, length, dest) %}
    SET LR1 CR0 ; SET LR6 CR0 ; SET LR11 CR0 ;;
    {% if start %}INC LR1 {{ start }} ;{% endif %} {% if dest %}INC LR6 {{ dest }} ;{% endif %} {% if length > 1 %}DEC LR11 {{ length - 1 }} ;{% endif %} ;;
pixel_{{ id }}:
    SET LR4 LR15 ; SUB LR3 LR2 {{ cr.pitch }} ; SET LR7 CR0 ;;
    INC LR4 1 ;;
tap_{{ id }}:
    LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.pitch }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; INC LR7 1 ; BLT.S LR7 {{ cr.k_last }} tap_{{ id }} ;;
    INC LR1 1 ; INC LR6 1 ; INC LR11 1 ; BLT.S LR11 CR0 pixel_{{ id }} ;;
    {% if start + length == 112 %}INC LR2 1 ;;{% endif %}
{% endmacro %}
{% macro row(id, start, count) %}
    {{ bias_init() }}
    {% set first = [count, 112 - start] | min %}
    {{ segment(id ~ '_a', start, first, 0) }}
    {% if count > first %}
    {{ segment(id ~ '_b', 0, count - first, first) }}
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full if count == 128 else cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    DEC LR5 1 ; SET LR8 CR0 ;;
spatial_channel:
    SET LR2 CR0 ; SET LR9 CR0 ;;
super:
    {% for b in range(7) %}
    {{ row('s' ~ b, (b * 128) % 112, 128) }}
    {% endfor %}
    INC LR9 1 ; {% if m // 896 > 1 %}BLT.S LR9 {{ cr.super_last }} super{% endif %} ;;
    {% for b in range(((m % 896) + 127) // 128) %}
    {{ row('t' ~ b, (b * 128) % 112, [128, (m % 896) - b * 128] | min) }}
    {% endfor %}
    ADD LR15 LR15 {{ cr.coeff_pitch }} ; INC LR8 1 ; BLT.S LR8 {{ cr.channel_last }} spatial_channel ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    DEC LR5 1 ; SET LR8 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
block:
    SET LR4 LR15 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
pixel:
    SET LR4 LR15 ; INC LR4 1 ; SET LR3 LR2 ;;
    SET LR7 CR0 ;;
tap:
    LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.pitch }} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ; BLT.S LR7 {{ cr.k_last }} tap ;;
    INC LR1 1 ; INC LR6 1 ; BLT.S LR1 {{ cr.group }} no_wrap ;;
    SET LR1 CR0 ; INC LR2 1 ;;
no_wrap:
    {% if m % 128 %}
    {% if m < 128 %}
    {% set limit = m % 128 %}
    {% else %}
    {% set limit = 128 %}
    {% endif %}
    {% else %}{% set limit = 128 %}{% endif %}
    {% if m > 128 and m % 128 %}
    SET LR10 CR0 ; INC LR10 {{ (m + 127) // 128 - 1 }} ; BLT.S LR9 LR10 full_check ;;
    SET LR10 CR0 ; INC LR10 {{ m % 128 }} ; BLT.S LR6 LR10 pixel ;;
    B write_block ;;
    {% endif %}
    {% if limit == 128 %}
    {% set pixel_limit = 128 %}
    {% else %}{% set pixel_limit = limit %}{% endif %}
    {% if not (m > 128 and m % 128) %}
    {% if pixel_limit < 128 %}
    SET LR10 CR0 ; INC LR10 {{ pixel_limit }} ; BLT.S LR6 LR10 pixel ;;
    {% else %}
    SET LR10 CR0 ; INC LR10 128 ; BLT.S LR6 LR10 pixel ;;
    {% endif %}
    B write_block ;;
    {% endif %}
    {% if m > 128 and m % 128 %}
full_check:
    SET LR10 CR0 ; INC LR10 128 ; BLT.S LR6 LR10 pixel ;;
    {% endif %}
write_block:
    INC LR9 1 ; BLT.S LR9 {{ cr.super_last }} write_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.last }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR15 LR15 {{ cr.coeff_pitch }} ; INC LR8 1 ; BLT.S LR8 {{ cr.channel_last }} channel ;;
    HALT ;;
write_full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B block ;;
{% endif %}
