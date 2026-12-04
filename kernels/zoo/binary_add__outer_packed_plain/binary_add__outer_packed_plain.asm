{% macro add_and_store(half, preloaded=false) %}
    {% if not preloaded %}LD.MULT R0 LR8 {{ cr.in0 }} ;;{% endif %}
    MULT.VE LR11 CR1 0 LR11 {{ cr.ds_pair }}.{{ half }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
{% endmacro %}

{% set p = [in1_d2, 128 // in1_d3] | min %}
{% set span = in1_d3 * (p if in1_d2 % p == 0 else 1) %}
{% if span % 2 == 0 %}
// An output pair never crosses an in1 row boundary. Scatter both pixels
// from each channel load, and load the next channel alongside the scatter.
{% macro gather_pair(advance, more) %}
    MULT.VE LR4 CR1 0 LR4 {{ cr.ds_pair }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 6 ; {% if advance %}ADDBI LRD2 1 ;{% endif %} {% if more %}ADD LR6 LR6 {{ cr.channel_stride }} ; LD.MULT R0 LR6 {{ cr.in1 }} ;{% else %}LD.MULT R0 LR8 {{ cr.in0 }} ;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.pair_src }} ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
pair:
    SET LR3 {{ cr.pair_dst }} ; SET LR6 LR5 ; SET LR7 {{ cr.out0_d1 }} ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
{% if out0_d1 > 1 %}
    {{ gather_pair(false, true) }} DEC LR7 2 ;;
{% if out0_d1 > 2 %}
channel:
    {{ gather_pair(true, true) }} DEC LR7 1 ; BNE LR7 CR1 channel ;;
{% endif %}
{% endif %}
    {{ gather_pair(out0_d1 > 1, false) }} INC LR10 2 ;;
    {{ add_and_store('L', true) }}
    INC LR8 1 ; INC LR9 2 ;;
    BEQ LR9 {{ cr.pixels }} finished ;;
    BEQ LR10 {{ cr.spatial_lanes }} next_input_row ; ADDBI LRD0 2 ;;
    B pair ;;
next_input_row:
    SET LR1 {{ cr.pair_src }} ; SET LR10 CR0 ; INC LR5 1 ; B pair ;;
finished:
    HALT ;;
{% else %}
{% macro scatter() %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR6 LR6 {{ cr.channel_stride }} ; BNE LR7 {{ cr.out0_d1 }} channel ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ; SET LR11 CR0 ;;
    SET LR5 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
pair:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
pixel:
    SET LR6 LR5 ; SET LR7 CR0 ;;
    // First channel uses the current destination; subsequent loads advance it.
    LD.MULT R0 LR6 {{ cr.in1 }} ; INC LR7 1 ;;
    {{ scatter() }}
    B pixel_scattered ;;
channel:
    LD.MULT R0 LR6 {{ cr.in1 }} ; ADDBI LRD2 1 ; INC LR7 1 ;;
    {{ scatter() }}

pixel_scattered:
    ADDBI LRD2 1 ;;
    INC LR9 1 ; INC LR4 1 ;;
    BNE LR4 {{ cr.spatial_lanes }} pixel_done ;;
    SET LR4 CR0 ; INC LR5 1 ;;
pixel_done:
    BNE LR10 CR0 store_pair ;;
    BEQ LR9 {{ cr.pixels }} tail ; SET LR10 CR1 ;;
    B pixel ;;
store_pair:
    {{ add_and_store('L') }}
    INC LR8 1 ; BNE LR9 {{ cr.pixels }} pair ;;
    HALT ;;
tail:
    {{ add_and_store('H') }}
    HALT ;;
{% endif %}
