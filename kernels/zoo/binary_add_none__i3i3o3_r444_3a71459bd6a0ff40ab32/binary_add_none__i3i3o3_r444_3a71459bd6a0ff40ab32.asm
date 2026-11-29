{% macro add_row(mask, branch='', reordered=false) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ 'LR6' if reordered else 'LR4' }} {{ branch }} ;;
{% endmacro %}
{% macro pipelined_row(advance) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; {{ advance }} ;;
{% endmacro %}
{% set pack = 128 // out0_d3 %}
{# Uniform masks let each store overlap the next in0 load. #}
{% if out0_d0 > 1 and out0_d1 > 1 %}
{# Input planes are channel-major; output planes are batch-major. #}
    INC LR2 128 ; SET LR8 {{ cr.batches }} ;;
batch:
    SET LR1 LR7 ; SET LR9 {{ cr.channels }} ;;
channel:
    SET LR3 {{ cr.width }} ;;
plane_row:
    BEQ LR3 CR0 plane_last ;;
    {{ add_row(cr.mask ~ '.L', '', true) }}
    INC LR6 1 ; DEC LR3 1 ; B plane_row ;;
plane_last:
    {{ add_row(cr.tail ~ '.L', '', true) }}
    INC LR6 1 ; ADD LR1 LR1 {{ cr.channel_skip }} ; DEC LR9 1 ;;
    BLT.S CR0 LR9 channel ;;
    ADD LR7 LR7 {{ cr.width }} ; DEC LR8 1 ;;
    INC LR7 1 ; BLT.S CR0 LR8 batch ;;
    HALT ;;
{% elif (out0_d2 <= pack or out0_d2 % pack == 0) and out0_d1 * out0_d0 * ((out0_d2 + pack - 1) // pack) > 1 %}
    DEC LR6 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
fast_row:
    {{ pipelined_row('INC LR5 1 ; LD.MULT R0 LR5 ' ~ cr.in0 ~ ' ; BLT.S LR5 ' ~ cr.last ~ ' fast_row') }}
    {{ pipelined_row('HALT') }}
{% else %}
    INC LR2 128 ;;
{% if out0_d2 > (128 // out0_d3) and out0_d2 % (128 // out0_d3) != 0 %}
    SET LR3 {{ cr.width }} ;;
loop:
    BEQ LR3 CR0 tail ;;
    {{ add_row(cr.mask ~ '.L') }}
    DEC LR3 1 ; BLT.S LR4 {{ cr.limit }} loop ;;
    HALT ;;
tail:
    {{ add_row(cr.tail ~ '.L') }}
    SET LR3 {{ cr.width }} ; BLT.S LR4 {{ cr.limit }} loop ;;
    HALT ;;
{% else %}
loop:
    {{ add_row(cr.mask ~ '.L', '; BLT.S LR4 ' ~ cr.limit ~ ' loop') }}
    HALT ;;
{% endif %}
{% endif %}
