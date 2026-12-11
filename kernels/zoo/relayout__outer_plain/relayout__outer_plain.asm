{# Gather width elements for every pixel; each source row supplies only one lane.
   Widths above one row are emitted in successive 128-element chunks. #}
{% macro gather(label, count) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR5 CR0 ;;
    SET LR4 CR0 ; ADDB LRD6 LR10 ; SET LR8 CR0 ;;
    ADDB LRD4 LR11 ; SUB LR3 LR14 {{ cr.stride }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.stride }} ;;
{% if count > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.stride }} ; INC LR8 1 ;;
{% if count > 2 %}
{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.stride }} ; ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR8 {{ lr.width_gather_loop }} {{ label }} ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
{% endif %}
{% endmacro %}
{% macro pixel_step(label) %}
    {{ gather(label, in0_d3) }}
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.lanes }} {{ label }}_nowrap ;;
    SET LR11 CR0 ; INC LR14 1 ;;
{{ label }}_nowrap:
{% endmacro %}
{% if in0_d3 > 128 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    SET LR15 CR0 ; DEC LR2 1 ;;
wide_plane:
    SET LR11 CR0 ; SET LR13 CR0 ;;
wide_pixel:
    SET LR14 LR12 ; SET LR9 CR0 ; SET LR10 CR0 ;;
{% for i in range((in0_d3 // 128 + 254) // 255) %}
    INC LR9 {{ [255, in0_d3 // 128 - i * 255] | min }} ;;
{% endfor %}
wide_chunk:
    SET LR1 CR0 ;;
    INC LR1 126 ;;
    {{ gather('wide_gather', 128) }}
    SET LR14 LR3 ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.regular_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    DEC LR9 1 ;;
    BNE LR9 CR0 wide_chunk ;;
{% if in0_d3 % 128 %}
    SET LR1 CR0 ;;
{% if in0_d3 % 128 > 2 %}
    INC LR1 {{ in0_d3 % 128 - 2 }} ;;
{% endif %}
    {{ gather('wide_tail_gather', in0_d3 % 128) }}
    INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endif %}
    INC LR11 1 ; INC LR13 1 ;;
    BLT.S LR11 {{ cr.lanes }} wide_nowrap ;;
    SET LR11 CR0 ; INC LR12 1 ;;
wide_nowrap:
    BLT.S LR13 {{ cr.groups }} wide_pixel ;;
{% for i in range((in0_d2 // 128 + 254) // 255) %}
    DEC LR12 {{ [255, in0_d2 // 128 - i * 255] | min }} ;;
{% endfor %}
    ADD LR12 LR12 {{ cr.plane_stride }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.channels }} wide_plane ;;
    SET LR15 CR0 ; ADD LR12 LR12 {{ cr.aux }} ;;
    BLT.S LR12 {{ cr.planes }} wide_plane ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    SET LR15 CR0 ; DEC LR2 1 ;;
plane:
    SET LR14 LR12 ; SET LR11 CR0 ; SET LR13 CR0 ;;
group:
    SET LR10 CR0 ;;
{% set p = 1 %}
{% if p <= 8 %}
{% if in0_d2 % p %}
    SET LR3 LR13 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups }} unrolled_full ;;
{% for i in range(in0_d2 % p) %}
    {{ pixel_step('tail_pixel_' ~ i) }}
{% endfor %}
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    B group_done ;;
unrolled_full:
{% endif %}
{% for i in range(p) %}
    {{ pixel_step('full_pixel_' ~ i) }}
{% endfor %}
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.regular_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% else %}
    SET LR9 CR0 ;;
pixel:
    {{ gather('width_loop', in0_d3) }}
    INC LR9 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.lanes }} nowrap ;;
    SET LR11 CR0 ; INC LR14 1 ;;
nowrap:
{% if in0_d2 % p %}
    SET LR3 LR13 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups }} full_pixels ;;
    SET LR8 CR0 ;;
    INC LR8 {{ in0_d2 % p }} ;;
    BLT.S LR9 LR8 pixel ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    B group_done ;;
full_pixels:
{% endif %}
    BLT.S LR9 {{ cr.aux }} pixel ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.regular_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endif %}
group_done:
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.groups }} group ;;
    ADD LR12 LR12 {{ cr.plane_stride }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.channels }} plane ;;
    SET LR15 CR0 ; ADD LR12 LR12 {{ cr.aux }} ;;
    BLT.S LR12 {{ cr.planes }} plane ;;
    HALT ;;
{% endif %}
