{% macro gather(label, limit, mask, count) %}
    SET LR11 LR9 ; SET LR12 CR0 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    DEC LR12 1 ;;
{% if count > 1 and count <= 32 %}
{% for i in range(count - 1) %}
    MULT.EE LR8 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.one }}.L ; LD.MULT R0 LR11 {{ cr.in1 }} ; INC LR12 1 ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR12 {{ cr.one }}.L ; ADD LR11 LR11 {{ cr.blocks }} ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% endfor %}
{% elif count > 1 %}
{{ label }}:
    MULT.EE LR8 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.one }}.L ; LD.MULT R0 LR11 {{ cr.in1 }} ; INC LR12 1 ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR12 {{ cr.one }}.L ; ADD LR11 LR11 {{ cr.blocks }} ; LD.MULT R0 LR11 {{ cr.in0 }} ; BLT.S LR12 {{ limit }} {{ label }} ;;
{% endif %}
    MULT.EE LR8 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.one }}.L ; LD.MULT R0 LR11 {{ cr.in1 }} ; INC LR12 1 ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR12 {{ cr.one }}.L ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
batch:
    SET LR6 CR0 ; SET LR7 LR3 ; SET LR8 CR0 ;;
pixel:
    SET LR9 LR7 ; SET LR10 CR0 ;;
chunk:
{% if out0_d1 > 128 %}
full_chunk:
    {{ gather('full_gather', 'LR13', 'CR15.L', 128) }}
    ADD LR9 LR9 LR14 ; INC LR10 1 ; BLT.S LR10 LR1 full_chunk ;;
{% endif %}
    {{ gather('last_gather', cr.chunk_size, cr.tail ~ '.L', (out0_d1 - 1) % 128 + 1) }}
    INC LR6 1 ; INC LR8 1 ; BLT.S LR6 {{ cr.width }} next_pixel ;;
    ADD LR3 LR3 {{ cr.batch_stride }} ; INC LR4 1 ; BLT.S LR4 {{ cr.batches }} batch ;;
    HALT ;;
next_pixel:
    BNE LR8 LR15 pixel ;;
    SET LR8 CR0 ; INC LR7 1 ; B pixel ;;
