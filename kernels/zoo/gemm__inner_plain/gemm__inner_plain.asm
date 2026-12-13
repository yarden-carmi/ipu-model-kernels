{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro dot(extra='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR12 {{full}}{{extra}} ;;
{% endmacro %}
{% macro store(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qr}} ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}} {{qo}} {{cr.out0}} LR1 ;;
{% endmacro %}
{# Traverse two channels as a single packed stream, splitting a row only
   when the next lane belongs to a different channel. Keep one weight row
   resident while reducing a K chunk for every token in the segment. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 {{cr.s0_n}} ; SET LR15 CR0 ;;
    INC LR15 128 ; SET LR3 {{cr.in0_d1}} ;;
pair:
    SET LR14 CR1 ;;
    INC LR14 1 ;;
row:
    SET LR2 CR0 ; SET LR7 LR15 ; LD.MULT R0 LR1 {{cr.addend}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qo}} ; ACC.ADD.FIRST ;;
segment:
    SET LR8 LR3 ; BLT.S LR3 LR7 have_count ;;
    SET LR8 LR7 ;;
have_count:
    SUB LR3 LR3 LR8 ; SUB LR7 LR7 LR8 ; ADD LR8 LR2 LR8 ;;
    DEC LR8 3 ; SET LR13 LR4 ; SET LR11 LR5 ;;
    SET LR9 {{cr.last_chunk}} ; LD.MULT R0 LR11 {{cr.w}} ;;
chunk:
    SET LR10 LR13 ; SUB LR12 LR2 CR1 ;;
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; INC LR13 1 ; INC LR11 1 ; BLT.S LR8 LR12 last_dot ;;
dot_loop:
    {{dot(' ; ADD LR10 LR10 ' ~ cr.chunks ~ ' ; LD.MULT.CYCLIC LR10 ' ~ cr.in0 ~ ' LR0 ; INC LR12 1 ; BLT.S LR12 LR8 dot_loop')}}
    {# The loop advances the lane in the same word as the reduction;
       start that pipelined loop with the destination one behind. #}
last_dot:
    {# Preload the following weight row; the final channel has a guard. #}
    {{dot(' ; LD.MULT R0 LR11 ' ~ cr.w ~ ' ; INC LR12 1 ; DEC LR9 1 ; BNE LR9 CR0 chunk')}}
    ADD LR2 LR12 CR1 ;;
    BEQ LR3 CR0 channel_end ;;
    ADD LR4 LR10 CR1 ; B full_row ;;
channel_end:
    SET LR4 CR0 ; SET LR5 LR11 ; SET LR3 {{cr.in0_d1}} ;;
    DEC LR6 1 ; DEC LR14 1 ;;
    BEQ LR14 CR0 pair_end ;;
    BNE LR7 CR0 segment ;;
full_row:
    LD.MULT R0 LR1 {{cr.in1}} ;;
    {{store(full)}}
    INC LR1 1 ; B row ;;
pair_end:
    LD.MULT R0 LR1 {{cr.in1}} ;;
    {{store(cr.tail ~ '.L')}}
    INC LR1 1 ; BNE LR6 CR0 pair ;;
    HALT ;;
