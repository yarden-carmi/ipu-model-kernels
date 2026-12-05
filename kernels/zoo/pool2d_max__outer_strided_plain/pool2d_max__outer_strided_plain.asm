{# A flat index is block*lane + row. Vertical taps advance by w in
   this coordinate system; a row wrap advances the cyclic lane shift.
   Only lanes whose entire clipped window exists are gathered later. #}
{% macro advance(row, lane, step, label) %}
    ADD {{ row }} {{ row }} {{ step }} ;;
    BLT.S {{ row }} {{ cr.block }} {{ label }} ;;
    SUB {{ row }} {{ row }} {{ cr.block }} ; INC {{ lane }} 1 ;;
{{ label }}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
image_row:
    SET LR5 LR1 ;;
    INC LR5 5 ;;
    BLT.S LR5 {{ cr.h }} bottom_ok ;;
    SET LR5 {{ cr.h }} ;;
bottom_ok:
    SET LR9 LR1 ;;
    DEC LR9 4 ;;
    BGE.S LR9 CR0 top_ok ;;
    SET LR9 CR0 ;;
top_ok:
    SUB LR5 LR5 LR9 ;;
    # All interior rows share the same nine-tap vertical plane.
    BLT.S LR1 {{ cr.reuse }} vertical_setup ;;
    BLT.S LR1 {{ cr.bottom }} horizontal_setup ;;
vertical_setup:
    SET LR6 CR0 ;;
vertical_row:
    SET LR7 LR6 ; SET LR8 CR0 ; SET LR9 CR1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.wide }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ;;
    BGE.S LR9 LR5 vertical_store ;;
vertical_tap:
{{ advance('LR7', 'LR8', cr.w, 'vertical_load') }}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{ cr.wide }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR9 1 ;;
    BLT.S LR9 LR5 vertical_tap ;;
vertical_store:
    ACTIVATE.QUANTIZE identity {{ cr.wide }}.L {{ cr.qf_in0 }}.L {{ cr.vertical }} LR6 ;;
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.block }} vertical_row ;;
    # Cache the nine-column maxima in the second half of scratch. The
    # vertical plane is reused across image rows, so these maxima are too.
    SET LR6 CR0 ; SET LR5 {{ cr.block }} ; SET LR8 {{ cr.block }} ;;
    DEC LR8 8 ;;
horizontal_plane:
    SET LR12 LR6 ; LD.MULT R0 LR6 {{ cr.vertical }} ;;
{% for tap in range(9) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.wide }}.L {{ cr.qf_in0 }}.L ; ACC.MAX{{ '.FIRST' if tap == 0 else '' }}{% if tap < 8 %} ; LD.MULT R0 LR12 {{ cr.vertical }} ; INC LR12 1{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.wide }}.L {{ cr.qf_in0 }}.L {{ cr.vertical }} LR5 ;;
    INC LR6 1 ; INC LR5 1 ;;
    BLT.S LR6 LR8 horizontal_plane ;;
horizontal_setup:
    SET LR6 LR2 ; SET LR8 LR3 ; SET LR10 CR0 ;;
    SET LR7 {{ cr.w }} ;;
    DEC LR7 4 ;;
{% macro gather(first) %}
    MULT.EE LR13 CR1 0 LR0 {{ cr.wide }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR11 {{ cr.one }}.L
{% endmacro %}
{% macro chunk(count, ds, suffix) %}
    SET LR11 CR0 ;;
pixel_{{ suffix }}:
    # Interior windows that stay in one lane need no per-tap bounds checks.
    SET LR9 LR6 ; BLT.S LR10 {{ cr.reuse }} clipped_{{ suffix }} ;;
    INC LR9 8 ; BGE.S LR10 LR7 clipped_{{ suffix }} ;;
    ADD LR12 LR6 {{ cr.block }} ; SET LR13 LR8 ; BGE.S LR9 {{ cr.block }} clipped_{{ suffix }} ;;
    LD.MULT R0 LR12 {{ cr.vertical }} ;;
    {{ gather(true) }} ; B pixel_done_{{ suffix }} ;;
clipped_{{ suffix }}:
    SET LR12 LR6 ; SET LR13 LR8 ; SET LR14 LR10 ;;
    INC LR14 5 ;;
    BLT.S LR14 {{ cr.w }} right_ok_{{ suffix }} ;;
    SET LR14 {{ cr.w }} ;;
right_ok_{{ suffix }}:
    SET LR15 LR10 ;;
    DEC LR15 4 ;;
    BGE.S LR15 CR0 left_ok_{{ suffix }} ;;
    SET LR15 CR0 ;;
left_ok_{{ suffix }}:
    SET LR9 LR12 ;;
    INC LR9 8 ;;
    LD.MULT R0 LR12 {{ cr.vertical }} ;;
    {{ gather(true) }} ; INC LR15 1 ; BGE.S LR9 {{ cr.block }} tap_{{ suffix }} ;;
    # Contiguous window: consume the current tap while loading its successor.
    INC LR12 1 ; DEC LR14 2 ;;
    LD.MULT R0 LR12 {{ cr.vertical }} ;;
pipeline_{{ suffix }}:
    {{ gather(false) }} ; LD.MULT R0 LR12 {{ cr.vertical }} ; INC LR12 1 ; INC LR15 1 ; BLT.S LR15 LR14 pipeline_{{ suffix }} ;;
    {{ gather(false) }} ;;
    B pixel_done_{{ suffix }} ;;
tap_{{ suffix }}:
{{ advance('LR12', 'LR13', 'CR1', 'load_' ~ suffix) }}
    LD.MULT R0 LR12 {{ cr.vertical }} ;;
    {{ gather(false) }} ; INC LR15 1 ;;
    BLT.S LR15 LR14 tap_{{ suffix }} ;;
pixel_done_{{ suffix }}:
    INC LR11 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.reuse }} next_{{ suffix }} ;;
{{ advance('LR6', 'LR8', 'CR1', 'next_' ~ suffix) }}
    BLT.S LR10 {{ count }} pixel_{{ suffix }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
{% endmacro %}
{% if w > 128 %}
{{ chunk(cr.full, cr.wide, 'full') }}
{% endif %}
{{ chunk(cr.w, cr.tail, 'tail') }}
    INC LR1 1 ;;
    BLT.S LR1 {{ cr.reuse }} next_row ;;
{{ advance('LR2', 'LR3', cr.w, 'next_row') }}
    BLT.S LR1 {{ cr.h }} image_row ;;
    HALT ;;
