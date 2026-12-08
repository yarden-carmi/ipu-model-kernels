{% macro add_row(prefetch, mask='CR15.L', shift=none, advance=true) %}
    {% if shift %}MULT.RC.VE {{ shift }}{% else %}MULT.VE LR0{% endif %} CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} {% if advance %}; INC LR1 1{% endif %} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR2 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {{ prefetch }} ;;
{% endmacro %}

{# The view traverses the original flat storage in (d2,d1,d0) order.
   An aligned input plane is contiguous until the 1024-pack padding. #}
{% if out0_d0 * out0_d1 == 64 and (out0_d1 * out0_d2) % 128 == 0 %}
    INC LR7 64 ;;
plane:
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
pair:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {{ add_row('', cr.tail ~ '.L', 'LR0', false) }}
    {{ add_row('; INC LR3 1 ; BLT.S LR3 ' ~ cr.penultimate ~ ' pair', cr.tail ~ '.L', 'LR7') }}
{% elif (out0_d0 * out0_d1) % 128 == 0 and (out0_d1 * out0_d2) % 128 == 0 %}
plane:
    SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if active_rows > 1 %}
loop:
    {{ add_row('; INC LR3 1 ; LD.MULT R0 LR1 ' ~ cr.in0 ~ ' ; BLT.S LR3 ' ~ cr.penultimate ~ ' loop') }}
{% endif %}
    {{ add_row('') }}
{% endif %}
{% if ((out0_d0 * out0_d1) % 128 == 0 or out0_d0 * out0_d1 == 64) and (out0_d1 * out0_d2) % 128 == 0 %}
    ADD LR1 LR1 {{ cr.input_gap }} ; INC LR5 1 ; BLT.S LR5 {{ cr.last_plane }} plane ;;
    HALT ;;
{% else %}
{# For unaligned sizes gather into the accumulator before adding the
   second operand. The high bytes of LR9 and LR11 select one lane each. #}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR7 128 ;;
gather:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR3 1 ; BLT.S LR3 {{ cr.source_last }} source_step ;;
    ADD LR1 LR1 {{ cr.input_gap }} ; SET LR3 CR0 ; SET LR9 CR0 ;;
    INC LR1 1 ; INC LR5 1 ;;
    BLT.S {{ cr.last_plane }} LR5 dst_step ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR0 LR0 dst_step ;;
source_step:
    ADDBI LRD8 1 ;;
    BGE.S LR9 CR0 dst_step ;;
    SET LR9 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
dst_step:
    INC LR6 1 ; BLT.S LR6 {{ cr.group_last }} group_continues ;;
    LD.MULT R1 LR2 {{ cr.in1 }} ;;
    MULT.VE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR11 CR0 ; SET LR6 CR0 ; SET LR4 LR2 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR2 1 ; BGE.S {{ cr.last_plane }} LR5 gather ;;
    HALT ;;
group_continues:
    ADDBI LRD10 1 ;;
    BGE.S LR11 CR0 gather ;;
    LD.MULT R1 LR2 {{ cr.in1 }} ;;
    MULT.VE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR11 CR0 ; SET LR4 LR2 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BEQ LR0 LR0 gather ;;
{% endif %}
