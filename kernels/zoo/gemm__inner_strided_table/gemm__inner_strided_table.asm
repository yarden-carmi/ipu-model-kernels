{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% macro store(fn, width, dst=cr.out0, ptr='LR10') %}
    ACTIVATE.QUANTIZE {{ fn }} {{ width }} {{ oq }} {{ dst }} {{ ptr }} ;;
{% endmacro %}
{% macro mac(scalar, op='ACC.ADD') -%}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ iq }} ; {{ op }}
{%- endmacro %}
{% macro bump(r,n) %}{% for i in range(0,n,255) %}INC {{r}} {{[255,n-i]|min}} ;;{% endfor %}{% endmacro %}
{% macro load_input() %}
    SET LR13 LR5 ; SET LR14 LR6 ;;
{% if in0_d2 > 128 %}
    {% for i in range(1, (in0_d2 + 127)//128) %}
    BLT.S LR14 {{ cr.pitch }} input_loaded_{{caller_id}} ;;
    DEC LR14 128 ; INC LR13 1 ;;
    {% endfor %}
{% endif %}
input_loaded_{{caller_id}}:
    LD.MULT R0 LR13 {{ cr.in0 }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ; SET LR9 CR0 ;;
    SET LR7 CR0 ; SET LR14 CR0 ;;
    DEC LR3 1 ;;
{% for i in range(5) %}
    {% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
    SET LR5 LR11 ; SET LR14 CR0 ;; INC LR5 4 ; INC LR14 255 ;; INC LR14 129 ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR14 ;;
pixel:
    SET LR4 CR0 ; SET LR15 LR12 ;;
    DEC LR4 1 ;;
    {# Gather the spatial lane from each channel of the handed input. #}
    SET LR5 LR7 ; SET LR6 CR0 ; SET LR14 CR0 ;;
    SET LR1 CR0 ;; {{ bump('LR1', in1_d3) }}
copy_xy:
    BLT.S LR5 LR1 copy_xy_done ;;
    SUB LR5 LR5 LR1 ; INC LR6 1 ; B copy_xy ;;
copy_xy_done:
    SET LR3 LR5 ; SET LR1 CR0 ;;
copy_channel:
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    SET LR5 CR0 ;; INC LR5 255 ;; INC LR5 129 ;;
    MULT.RC.VE LR5 LR6 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR14 {{ cr.copy_tail }}.H ;;
    {{ bump('LR3', in1_d3 * ((in1_d2 + 127)//128)) }}
    INC LR1 1 ; INC LR14 1 ;;
    SET LR5 CR0 ;; {{ bump('LR5', in1_d1) }}
    BEQ LR1 LR5 copy_last ;;
    SET LR5 CR0 ;; INC LR5 128 ;;
    BLT.S LR14 LR5 copy_channel ;;
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in1 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; SET LR14 CR0 ; B copy_channel ;;
copy_last:
{% if in1_d1 % 128 %}
    SET LR5 CR0 ;; INC LR5 5 ;;
    ACTIVATE.QUANTIZE identity {{ cr.copy_tail }}.L {{ cr.qf_in1 }}.L {{ cr.activated }} LR5 ;;
{% else %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in1 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ;;
{% endif %}
tile:
    SET LR5 LR2 ; SET LR6 LR9 ; SET LR1 LR8 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('CR1') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {% set caller_id = 'first' %}{{ load_input() }}
tap:
    {{ mac('LR14') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR14') }} ; DEC LR1 1 ; BEQ LR1 CR1 finish_tile ;;
    {{ bump('LR5', (m // in0_d2) * ((in0_d2 + 127)//128)) }}
{% if m % in0_d2 %}
    {{ bump('LR6', m % in0_d2) }}
    SET LR13 CR0 ;; {{ bump('LR13', in0_d2) }}
    BLT.S LR6 LR13 no_carry ;;
    SUB LR6 LR6 LR13 ;; {{ bump('LR5', (in0_d2 + 127)//128) }}
no_carry:
{% endif %}
    {% set caller_id = 'next' %}{{ load_input() }}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; B tap ;;
finish_tile:
    {# Average four centered sub-bin samples of the same SiLU table. #}
    LD.MULT R0 LR11 {{ cr.w }} ; SET LR5 LR11 ; SET LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.activated }} LR1 ;;
{% for i in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.activated }} LR1 ;;
{% endfor %}
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.activated }} LR0 ;;
{% for i in range(4) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if i < 3 %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.activated }} LR0 {% endif %};;
{% endfor %}
{% if in1_d1 % 128 %}
    BNE LR15 LR12 regular_store ;;
    {# Only the concatenation boundary needs both sources in one row. #}
    SET LR5 CR0 ;; INC LR5 5 ;;
    LD.MULT R0 LR5 {{ cr.activated }} ;;
    {# Preserve the activation in R_ACC while masking the copy with a staged row. #}
    {{ store('identity', ds, cr.activated, 'LR0') }}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.copy_tail }}.L {{ cr.qf_in1 }}.L {{ cr.activated }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.activated }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.activated }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ;;
    {{ store('identity', tail if (out0_d1 + 127) // 128 - in1_d1 // 128 == 1 else ds) }}
    B stored ;;
regular_store:
{% endif %}
    BEQ LR15 CR1 last_tile ;;
    {{ store('identity', ds) }}
    B stored ;;
last_tile:
    {{ store('identity', tail) }}
stored:
    INC LR10 1 ; DEC LR15 1 ; BLT.S CR1 LR15 tile ;;
    INC LR7 1 ;;
    BEQ LR7 {{ cr.pixels }} done ;;
    INC LR9 1 ; SET LR13 CR0 ;; {{ bump('LR13', in0_d2) }}
    BLT.S LR9 LR13 pixel ;;
    SET LR9 CR0 ;; {{ bump('LR2', (in0_d2 + 127)//128) }} B pixel ;;
done:
    HALT ;;
