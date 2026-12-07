{% if out0_d2 == 144 and out0_d0 <= 8 and (out0_d0 * out0_d1) % 128 == 0 %}
// Each group of sixteen logical rows occupies eighteen packed output rows.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
batch144:
    SET LR4 CR0 ; SET LR5 LR10 ; SET LR11 CR0 ;;
group144:
    {% for r in range(18) %}
    {% set start = r * 128 %}
    {% set b = start // 144 %}
    {% set c = start % 144 %}
    {% set n = [128, 144 - c] | min %}
    {% for s in range(2 if n < 128 else 1) %}
    {% set bb = b + s %}
    {% set cc = c if s == 0 else 0 %}
    {% set count = n if s == 0 else 128 - n %}
    SET LR6 LR4 ; SET LR7 LR5 ; SET LR2 CR0 ;;
    {% for k in range((cc * (out0_d0 * out0_d1 // 128) + 254) // 255) %}
    INC LR6 {{ [255, cc * (out0_d0 * out0_d1 // 128) - 255*k] | min }} ;;
    {% endfor %}
    {% if bb %}INC LR7 {{ bb * out0_d0 }} ;;{% endif %}
    {% if s %}INC LR2 {{ n }} ;;{% endif %}
    DEC LR2 1 ; SET LR12 CR0 ;;
g144_{{ r }}_{{ s }}:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; INC LR2 1 ; INC LR12 1 ; ADD LR6 LR6 {{ cr.step }} ;;
    {% if count == 128 %}BLT.S LR12 LR13 g144_{{ r }}_{{ s }} ;;{% else %}
    SET LR9 CR0 ;;
    INC LR9 {{ count }} ;;
    BLT.S LR12 LR9 g144_{{ r }}_{{ s }} ;;
    {% endif %}
    {% endfor %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    {% endfor %}
    INC LR11 16 ; INC LR5 {{ 16 * out0_d0 }} ;;
    BLT.S LR5 LR13 group144_origin ;;
    DEC LR5 128 ; INC LR4 1 ;;
group144_origin:
    BLT.S LR11 {{ cr.out0_d1 }} group144 ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.out0_d0 }} batch144 ;;
    HALT ;;
{% else %}
// Walk the logical output in packed order.  The input view has physical
// offset a + A*b + A*B*c in the densely packed input.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
row:
    SET LR2 CR0 ; SET LR12 CR0 ;;
    DEC LR2 1 ;;
gather:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; INC LR2 1 ; INC LR8 1 ; INC LR12 1 ;;
    ADD LR6 LR6 {{ cr.step }} ; {% if (out0_d0 * out0_d1) % 128 %}INC LR7 {{ (out0_d0 * out0_d1) % 128 }} ;{% endif %} ;;
{% if (out0_d0 * out0_d1) % 128 %}
    BLT.S LR7 LR13 normalized ;;
    DEC LR7 128 ; INC LR6 1 ;;
normalized:
{% endif %}
    BLT.S LR8 {{ cr.out0_d2 }} next ;;
    SET LR8 CR0 ; INC LR9 1 ; ADD LR5 LR5 {{ cr.out0_d0 }} ;;
    BLT.S LR5 LR13 origin_ok ;;
    DEC LR5 128 ; INC LR4 1 ;;
origin_ok:
    BLT.S LR9 {{ cr.out0_d1 }} batch_ok ;;
    SET LR9 CR0 ; INC LR10 1 ; SET LR4 CR0 ;;
    SET LR5 LR10 ;;
batch_ok:
    SET LR6 LR4 ; SET LR7 LR5 ;;
next:
    BLT.S LR12 LR13 gather ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
{% endif %}
