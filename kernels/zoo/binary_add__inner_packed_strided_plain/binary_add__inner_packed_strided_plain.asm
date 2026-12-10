{% set d = out0_d2 %}
{% set rem = out0_d0*out0_d1 % 128 %}
{% if out0_d0 == 4 and out0_d1 % 16 == 0 and d <= 256 and d % 128 != 0 %}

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
    SET LR6 {{ cr.step }}.L ; SET LR7 {{ cr.step }}.L ;;
{% endif %}
batch:
    SET LR8 LR10 ; SET LR4 CR0 ; SET LR11 CR0 ;;
item:
    SET LR3 LR4 ; SET LR9 LR8 {% if rem %}; SET LR6 {{ cr.step }}.L{% endif %} ;;
{% if rem %}
    SET LR7 {{ cr.pair_zero }}.L ;;
    INC.MODP2 LR9 LR5 7 ; BLT.S LR8 LR5 gather_start ;;
    SET LR6 {{ cr.pair_zero }}.L ; SET LR7 {{ cr.step }}.L ;;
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
{% else %}
// Same gather, with a general row/lane carry for the view stride.
{% set padded_in = in0_d0 > 1 and (in0_d1 * in0_d2) % 128 != 0 %}
{% macro load_input(tag) %}
{% if padded_in %}
    SET LR12 LR3 ; SET LR0 LR9 ; SET LR7 CR0 ;;
locate_{{ tag }}:
    BLT.S LR12 {{ cr.chunk }} input_{{ tag }} ;;
    BNE LR12 {{ cr.chunk }} cross_{{ tag }} ;;
    BLT.S LR0 {{ cr.lane_step }}.H input_{{ tag }} ;;
cross_{{ tag }}:
    SUB LR12 LR12 {{ cr.chunk }} ; SUB LR0 LR0 {{ cr.lane_step }}.H ; ADD LR7 LR7 {{ cr.chunk }} ;;
    INC LR7 1 ;;
    BGE.S LR0 CR0 locate_{{ tag }} ;;
    INC LR0 128 ; DEC LR12 1 ; B locate_{{ tag }} ;;
input_{{ tag }}:
    ADD LR12 LR12 LR7 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
{% else %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% endif %}
{% endmacro %}
{% macro scalar_add() %}
    MULT.EE {{ 'LR0' if padded_in else 'LR12' }} CR1 0 {{ 'LR7' if padded_in else 'LR0' }} CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L
{% endmacro %}
    INC LR13 128 ; DEC LR1 1 ; DEC LR5 1 ;;
batch:
    SET LR8 LR10 ; SET LR4 CR0 ; SET LR11 CR0 ;;
item:
    SET LR3 LR4 ; SET LR9 LR8 ; SET LR6 CR0 ;;
{% macro general(tag, n, mask) %}
    SET LR2 {{ cr.minus_one }} ; INC LR1 1 {% if not padded_in %}; SET LR12 LR9{% endif %} ;;
    {{ load_input(tag ~ '_first') }}
{% if padded_in %}
    SET LR7 CR0 ;;
{% endif %}
gather_{{ tag }}:
{% if padded_in %}
    {{ scalar_add() }} ; INC LR2 1 ; BEQ LR2 {{ cr.tail if n != 128 else cr.scalar }}.H add_{{ tag }} ;;
    ADD LR3 LR3 {{ cr.step }}.L ; ADD LR9 LR9 {{ cr.lane_step }}.L ; BLT.S LR9 {{ cr.step }}.H load_{{ tag }} ;;
    DEC LR9 128 ; INC LR3 1 ;;
load_{{ tag }}:
    {{ load_input(tag ~ '_next') }}
    SET LR7 CR0 ; B gather_{{ tag }} ;;
{% else %}
    {{ scalar_add() }} ; INC LR2 1 ; ADD LR3 LR3 {{ cr.step }}.L ; ADD LR9 LR9 {{ cr.lane_step }}.L ; BLT.S LR9 {{ cr.step }}.H load_{{ tag }} ;;
    DEC LR9 128 ; INC LR3 1 ;;
load_{{ tag }}:
    LD.MULT R0 LR3 {{ cr.in0 }} ; SET LR12 LR9 ; BLT.S LR2 {{ cr.tail if n != 128 else cr.scalar }}.H gather_{{ tag }} ;;
    {{ scalar_add() }} ; INC LR2 1 ;;
{% endif %}
add_{{ tag }}:
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR5 1 {% if padded_in %}; SET LR0 CR0{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
{% if d > 128 %}
full_chunk:
    {{ general('full', 128, 'CR15.L') }}
    ADD LR3 LR3 {{ cr.step }}.L ; ADD LR9 LR9 {{ cr.lane_step }}.L ; INC LR6 1 ; BLT.S LR9 {{ cr.step }}.H next_chunk ;;
    DEC LR9 128 ; INC LR3 1 ;;
next_chunk:
{% if padded_in %}
    INC LR7 {{ (d-1)//128 }} ;;
{% endif %}
    BLT.S LR6 {{ lr.full_chunks }} full_chunk ;;
{% endif %}
    {{ general('tail', (d-1)%128+1, cr.tail ~ '.L') }}
    INC LR8 {{ out0_d0 }} ; INC LR11 1 ;;
    BLT.S LR8 LR13 item_next ;;
    DEC LR8 128 ; INC LR4 1 ;;
item_next:
    BLT.S LR11 {{ lr.out0_d1 }} item ;;
{% if d % 128 == 0 and out0_d1 % 256 %}
    SET LR12 CR0 ;;
    INC LR12 {{ (256 - out0_d1 % 256) * (d // 128) }} ;;
pad:
    INC LR5 1 ; DEC LR12 1 ; ACTIVATE.QUANTIZE identity {{ cr.pair_zero }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; BLT.S CR1 LR12 pad ;;
{% endif %}
    INC LR10 1 ;;
    BLT.S LR10 LR14 batch ;;
{% endif %}
    HALT ;;
