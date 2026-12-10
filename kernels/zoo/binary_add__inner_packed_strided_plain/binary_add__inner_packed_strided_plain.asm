{% set d = out0_d2 %}
{% set rem = out0_d0*out0_d1 % 128 %}

// The inherited gather now reads the strided view directly into the output
// accumulator. An aligned row of in1 completes the sum without staging it.
{% macro pair(tag, last, counted=false) %}
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; INC LR2 1 ; ADD LR3 LR3 LR6 ; LD.MULT R0 LR3 {{ cr.in0 }} {% if counted %}; DEC LR12 1{% endif %} ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; INC LR2 1 {% if last %}; LD.MULT R0 LR1 {{ cr.in1 }}{% else %}; ADD LR3 LR3 LR7 ; LD.MULT R0 LR3 {{ cr.in0 }} {% if counted %}; BLT.S LR0 LR12 gather_{{ tag }}{% endif %}{% endif %} ;;
{% endmacro %}

{% macro gather(tag, n, mask) %}
    SET LR2 {{ cr.minus_one }} ; INC LR1 1 ; LD.MULT R0 LR3 {{ cr.in0 }} {% if n > 64 %}; SET LR12 CR0{% endif %} ;;
{% if n > 64 %}
    INC LR12 {{ n//2-1 }} ;;
gather_{{ tag }}:
    {{ pair(tag, false, true) }}
    {{ pair(tag, true) }}
{% else %}
    {% for i in range(n//2) %}
    {{ pair(tag, loop.last) }}
    {% endfor %}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}

    INC LR13 128 ; DEC LR1 1 ;;
{% if rem %}
    INC LR5 64 ;;
{% else %}
    SET LR6 {{ cr.step }} ; SET LR7 {{ cr.step }} ;;
{% endif %}
batch:
    SET LR8 LR10 ; SET LR4 CR0 ; SET LR11 CR0 ;;
item:
    SET LR3 LR4 ; SET LR9 LR8 {% if rem %}; SET LR6 {{ cr.step }}{% endif %} ;;
{% if rem %}
    SET LR7 {{ cr.step_pair }} ;;
    INC.MODP2 LR9 LR5 7 ; BLT.S LR8 LR5 gather_start ;;
    SET LR6 {{ cr.step_pair }} ; SET LR7 {{ cr.step }} ;;
gather_start:
{% endif %}
{% if d > 128 %}
    {{ gather('full', 128, 'CR15.L') }}
    ADD LR3 LR4 {{ cr.chunk }} ;;
{% endif %}
    {{ gather('tail', d if d <= 128 else d-128, cr.tail ~ '.L') }}
    INC LR8 {{ out0_d0 }} ; INC LR11 1 ;;
    BLT.S LR8 LR13 item_next ;;
    DEC LR8 128 ; INC LR4 1 ;;
item_next:
    BLT.S LR11 {{ lr.out0_d1 }} item ;;
    INC LR10 1 ;;
    BLT.S LR10 LR14 batch ;;
    HALT ;;
