{# Gather one channel from consecutive pixel rows into an output row. #}
{% macro chunk(n, tag) %}
    SET LR5 CR0 ; SET LR7 CR1 ;;
    DEC LR5 1 ;;
gather_{{ tag }}:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR12 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR5 1 ; INC LR11 1 ; BNE LR11 LR15 no_wrap_{{ tag }} ;;
    SET LR11 CR0 ; SET LR12 LR4 ; ADD LR1 LR1 {{ cr.stride }} ; B next_{{ tag }} ;;
no_wrap_{{ tag }}:
    INC LR12 {{ in0_d1 }} ;;
next_{{ tag }}:
    INC LR7 1 ; BLT.S LR7 {{ cr.gather_full_end if n == 128 else cr.gather_tail_end }} gather_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_full if n == 128 else cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    DEC LR2 1 ;;
plane:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
channel:
    ADD LR1 LR9 LR10 ;;
    SET LR11 CR0 ; SET LR12 LR4 ;;
{% if in0_d3 // 128 %}
    SET LR8 CR0 ;;
chunks:
    {{ chunk(128, 'full') }}
    INC LR8 1 ; BLT.S LR8 {{ cr.chunk_end }} chunks ;;
{% endif %}
{% if in0_d3 % 128 %}
    {{ chunk(in0_d3 % 128, 'tail') }}
{% endif %}
    INC LR3 1 ; INC LR4 1 ;;
    BNE LR4 {{ cr.gather_full_end }} wrapped ;;
    SET LR4 CR0 ; INC LR10 1 ; B wrapped ;;
wrapped:
    BLT.S LR3 {{ cr.channel_end }} channel ;;
    ADD LR9 LR9 {{ cr.batch_stride }} ; INC LR6 1 ; BLT.S LR6 {{ cr.plane_end }} plane ;;
    HALT ;;
