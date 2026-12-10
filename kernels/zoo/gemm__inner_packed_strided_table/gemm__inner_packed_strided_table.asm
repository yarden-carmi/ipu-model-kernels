{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set packed = n <= 128 and in1_d1 % 128 + n > 128 %}
{% macro store(fn, width, dst=cr.out0, ptr='LR10') %}
    ACTIVATE.QUANTIZE {{ fn }} {{ width }} {{ oq }} {{ dst }} {{ ptr }} ;;
{% endmacro %}
{% macro mac(scalar, op='ACC.ADD') -%}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ iq }} ; {{ op }}
{%- endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ; SET LR9 CR0 ;;
    SET LR7 CR0 ; SET LR14 CR0 ;;
    DEC LR3 1 ; INC LR14 127 ;;
{% for i in range(5) %}
    {% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% if m % 128 %}
    INC LR13 {{ 128 - m % 128 }} ;;
{% endif %}
pixel:
    SET LR4 CR0 ; SET LR15 LR12 ;;
    DEC LR4 1 ;;
{% if in1_d1 >= 128 %}
    SET LR1 CR0 ;;
    INC LR1 {{ in1_d1 // 128 }} ;;
copy:
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; DEC LR1 1 ; BLT.S CR1 LR1 copy ;;
{% endif %}
tile:
    SET LR5 LR2 ; SET LR6 LR9 ; SET LR1 LR8 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('CR1') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if m == 64 and k % 2 == 0 %}
    SET LR1 CR0 ;;
    INC LR1 {{ k // 2 }} ;;
pair64:
    {{ mac('LR6') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR6') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    INC LR6 64 ;;
    {{ mac('LR6') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR6') }} ; DEC LR1 1 ; BEQ LR1 CR1 finish_tile ;;
    INC LR5 1 ; DEC LR6 64 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; B pair64 ;;
{% elif m % 128 == 0 %}
    {# Stream the next input during the residual MAC, without a load past k. #}
{% if k > 1 %}
tap_aligned:
    {{ mac('LR6') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ADD LR5 LR5 {{ cr.pitch }} ;;
    {{ mac('LR6') }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; DEC LR1 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S CR1 LR1 tap_aligned ;;
{% endif %}
    {{ mac('LR6') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR6') }} ;;
{% else %}
tap:
    {{ mac('LR6') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR6') }} ; DEC LR1 1 ; BEQ LR1 CR1 finish_tile ;;
    BLT.S LR6 LR13 no_carry ;;
    DEC LR6 {{ 128 - m % 128 }} ; ADD LR5 LR5 {{ cr.pitch }} ;;
    INC LR5 1 ; B next_tap ;;
no_carry:
    INC LR6 {{ m % 128 }} ; ADD LR5 LR5 {{ cr.pitch }} ;;
next_tap:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; B tap ;;
{% endif %}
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
{% if packed %}
    SET LR5 LR10 ;; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ tail }} {{ oq }} {{ cr.out0 }} LR5 ;;
    {{ store('identity', ds, cr.activated, 'LR0') }}
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ; SET LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.copy_tail }}.L {{ cr.qf_in1 }}.L {{ cr.activated }} LR1 ;;
    SET LR5 LR11 ;; INC LR5 4 ; LD.MULT R0 LR5 {{ cr.w }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.activated }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.activated }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.out0 }} LR10 ;;
    INC LR10 2 ;;
{% else %}
{% if in1_d1 % 128 %}
    BNE LR15 LR12 regular_store ;;
    {# Only the concatenation boundary needs both sources in one row. #}
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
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
{% endif %}
    INC LR7 1 ;;
    BEQ LR7 {{ cr.pixels }} done ;;
    INC.MODP2 LR9 CR1 7 ; BLT.S LR9 LR14 pixel ;;
    INC LR2 1 ; B pixel ;;
done:
    HALT ;;
