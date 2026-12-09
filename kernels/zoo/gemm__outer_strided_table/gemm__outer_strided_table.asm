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
    SET LR14 LR5 ; SET LR6 CR0 ; SET LR13 {{ cr.pitch }} ;;
{% if in0_d0 <= 32 %}
{% for i in range(in0_d0 - 1) %}
    BLT.S LR14 LR13 plane_done_{{ caller_id }} ;;
    SUB LR14 LR14 LR13 ; {{ bump('LR6', ((in0_d1 + 127) // 128) * in0_d2) }}
{% endfor %}
{% else %}
plane_{{ caller_id }}:
    BLT.S LR14 LR13 plane_done_{{ caller_id }} ;;
    SUB LR14 LR14 LR13 ; {{ bump('LR6', ((in0_d1 + 127) // 128) * in0_d2) }} B plane_{{ caller_id }} ;;
{% endif %}
plane_done_{{ caller_id }}:
    SET LR3 CR0 ;;
{% for i in range((in0_d1 - 1).bit_length() - 1, -1, -1) %}
    SET LR13 CR0 ;; {{ bump('LR13', in0_d2) }}
{% for j in range(i) %}
    ADD LR13 LR13 LR13 ;;
{% endfor %}
    BLT.S LR14 LR13 dim_skip_{{ caller_id }}_{{ i }} ;;
    SUB LR14 LR14 LR13 ;; {{ bump('LR3', 2 ** i) }}
dim_skip_{{ caller_id }}_{{ i }}:
{% endfor %}
{% for i in range((in0_d1 + 127) // 128) %}
    ADD LR6 LR6 LR14 ;;
{% endfor %}
    SET LR14 LR3 ; SET LR13 CR0 ;; INC LR13 128 ;;
block_{{ caller_id }}:
    BLT.S LR14 LR13 block_done_{{ caller_id }} ;;
    SUB LR14 LR14 LR13 ; INC LR6 1 ; B block_{{ caller_id }} ;;
block_done_{{ caller_id }}:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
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
    SET LR3 CR0 ; SET LR1 CR0 ;;
{% for i in range((in1_d1 + 127) // 128) %}
    ADD LR3 LR3 LR7 ;;
{% endfor %}
    SET LR1 CR0 ;;
{% for i in range((in1_d1 + 127) // 128) %}
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
{% if not loop.last or in1_d1 % 128 == 0 %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in1 }}.L {{ cr.out0 }} LR10 ;; INC LR10 1 ;;
{% else %}
    SET LR5 CR0 ;; INC LR5 5 ;;
    ACTIVATE.QUANTIZE identity {{ cr.copy_tail }}.L {{ cr.qf_in1 }}.L {{ cr.activated }} LR5 ;;
{% endif %}
    INC LR3 1 ;;
{% endfor %}
{% if false %}
{% if in1_d1 % 128 %}
    SET LR5 CR0 ;; INC LR5 5 ;;
    ACTIVATE.QUANTIZE identity {{ cr.copy_tail }}.L {{ cr.qf_in1 }}.L {{ cr.activated }} LR5 ;;
{% else %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in1 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ;;
{% endif %}
{% endif %}
tile:
    SET LR5 LR7 ; SET LR1 LR8 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('CR1') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {% set caller_id = 'first' %}{{ load_input() }}
tap:
    {{ mac('LR14') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR14') }} ; DEC LR1 1 ; BEQ LR1 CR1 finish_tile ;;
    {{ bump('LR5', m) }}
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
    INC LR9 1 ; SET LR13 CR0 ;; {{ bump('LR13', 128) }}
    BLT.S LR9 LR13 pixel ;;
    SET LR9 CR0 ;; INC LR2 1 ; B pixel ;;
done:
    HALT ;;
