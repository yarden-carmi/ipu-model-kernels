# LR3: physical row; LR4: lane; LR5: unpadded offset in physical plane.
# LR10..12 save the same cursor at the start of the logical item.
{% macro normalize(tag, row, lane, raw, crosses=true) %}
{% if in0_d1 * in0_d2 % 128 != 0 and crosses %}
{{ tag }}_plane:
    BLT.S {{ raw }} {{ cr.plane }} {{ tag }}_lane ;;
    SUB {{ raw }} {{ raw }} {{ cr.plane }} ; ADD {{ lane }} {{ lane }} {{ cr.plane_pad }} ; B {{ tag }}_plane ;;
{% endif %}
{{ tag }}_lane:
    BLT.S {{ lane }} LR15 {{ tag }}_ready ;;
    DEC {{ lane }} 128 ; INC {{ row }} 1 ; B {{ tag }}_lane ;;
{{ tag }}_ready:
{% endmacro %}

{% macro store(ds, act=act_out0 | default('identity')) %}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR2 CR0 ;;
    INC LR1 1 ;;
{% endmacro %}

{% macro set_count(reg, n) %}
    SET {{ reg }} CR0 ;;
    {% for digit in [4096, 256, 16, 1] %}
    {% if n >= digit * 16 %}
    {% for bit in range(4) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    {% endfor %}
    {% endif %}
    {% if n // digit % 16 %}
    INC {{ reg }} {{ n // digit % 16 }} ;;
    {% endif %}
    {% endfor %}
{% endmacro %}

{% macro group(n, tag, ds) %}
    SET LR13 CR0 ;; INC LR13 {{ n }} ;;
{{ tag }}_item:
    SET LR3 LR10 ; SET LR4 LR11 ; SET LR5 LR12 ;;
    {{ set_count('LR6', out0_d2) }}
{{ tag }}_value:
    BNE LR2 CR0 {{ tag }}_gather ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ;;
    MULT.VE LR15 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
{{ tag }}_gather:
    LD.MULT R0 LR3 {{ cr.in0 }} ; DEC LR6 1 ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.one_lane }}.L ; BLT.S LR2 LR7 {{ tag }}_more_lanes ;;
    {{ store('CR15.L') }}
    B {{ tag }}_advance ;;
{{ tag }}_more_lanes:
    INC LR2 1 ; BEQ LR6 CR0 {{ tag }}_next ;;
    {% if (in0_d0 * in0_d1) % 128 == 0 and (in0_d1 * in0_d2) % 128 == 0 %}
    ADD LR3 LR3 {{ cr.step_rows }} ; B {{ tag }}_value ;;
    {% endif %}
{{ tag }}_advance:
    BEQ LR6 CR0 {{ tag }}_next ;;
    ADD LR3 LR3 {{ cr.step_rows }} ; ADD LR4 LR4 {{ cr.step_lanes }} ; ADD LR5 LR5 {{ cr.step }} ;;
    {% if (in0_d0 * in0_d1) % 128 != 0 or (in0_d1 * in0_d2) % 128 != 0 %}
    {{ normalize(tag ~ '_src', 'LR3', 'LR4', 'LR5') }}
    {% endif %}
    B {{ tag }}_value ;;
{{ tag }}_next:
    INC LR10 {{ in0_d0 // 128 }} ; INC LR11 {{ in0_d0 % 128 }} ;;
    {% if (in0_d1 * in0_d2) % 128 != 0 %}
    {{ set_count('LR7', in0_d0) }}
    ADD LR12 LR12 LR7 ;;
    SET LR7 LR15 ;; DEC LR7 1 ;;
    {% endif %}
    {{ normalize(tag ~ '_item', 'LR10', 'LR11', 'LR12') }}
    DEC LR13 1 ; BNE LR13 CR1 {{ tag }}_item ;;
    {% if n * out0_d2 % 128 != 0 %}
    {{ store(ds) }}
    {% endif %}
    {% set padded = (16 * out0_d2 + 127) // 128 - (n * out0_d2 + 127) // 128 %}
    {% if padded %}
    {{ set_count('LR7', padded) }}
    MULT.EE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
{{ tag }}_pad:
    {{ store('CR15.L', 'identity') }}
    DEC LR7 1 ; BNE LR7 CR1 {{ tag }}_pad ;;
    SET LR7 LR15 ;; DEC LR7 1 ;;
    {% endif %}
{% endmacro %}

    SET LR15 CR0 ;; INC LR15 128 ;;
    SET LR7 LR15 ;; DEC LR7 1 ;;
    {{ set_count('LR9', out0_d0) }}
batch:
    SET LR10 CR0 ; SET LR11 LR14 ; SET LR12 LR14 ;;
    {{ normalize('batch', 'LR10', 'LR11', 'LR12') }}
{% if out0_d1 // 16 %}
    {{ set_count('LR8', out0_d1 // 16) }}
groups:
    {{ group(16, 'full', cr.tails ~ '.H') }}
    DEC LR8 1 ; BNE LR8 CR1 groups ;;
{% endif %}
{% if out0_d1 % 16 %}
    {{ group(out0_d1 % 16, 'partial', cr.tails ~ '.L') }}
{% endif %}
    INC LR14 1 ; DEC LR9 1 ; BNE LR9 CR1 batch ;;
    HALT ;;
