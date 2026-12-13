{# LR1: packed row, LR2: output lane, LR3/LR4: m/n,
   LR5/LR6: input/weight base for the dot, LR7: position within pair. #}
{% set full = cr.full ~ '.L' %}
{% macro add(q, op) %}
    MULT.VE LR0 CR1 0 LR0 {{full}} {{q}}.L ; ACC.ADD{{op}}
{%- endmacro %}
{% macro store(ds, offset='LR1') %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} {{offset}}
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
row:
    SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.c}} ;;
    {{add(cr.qf_in0, '.FIRST')}} ; LD.MULT R0 LR1 {{cr.in1}} ;;
    {{add(cr.qf_in1, '')}} ;;
dot:
    SET LR8 LR5 ; SET LR9 LR6 ; SET LR10 {{cr.chunks}} ; LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
tap:
    LD.MULT R0 LR9 {{cr.w}} ; BEQ LR10 CR1 dot_done ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{cr.qf_in0}}.L ; AGG.SUM LR2 {{full}} ; DEC LR10 1 ; INC LR8 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ; B tap ;;
dot_done:
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{cr.qf_in0}}.L ; AGG.SUM LR2 {{full}} ; INC LR3 1 ; ADD LR5 LR5 {{cr.chunks}} ; BEQ LR3 {{cr.m_last}} channel_done ;;
lane_done:
    BLT.S LR2 {{cr.lane_last}} dot ; INC LR2 1 ; SET LR11 LR1 ;;
    {{store(cr.full, 'LR11')}} ; INC LR1 1 ; B row ;;
channel_done:
    BEQ LR4 {{cr.n_last}} finish ;;
    SET LR3 CR0 ; SET LR5 CR0 ; ADD LR6 LR6 {{cr.chunks}} ;;
    INC LR4 1 ; BEQ LR7 CR1 pair_done ;;
    SET LR7 CR1 ; B lane_done ;;
pair_done:
    {{store(cr.packed_tail)}} ; SET LR7 CR0 ;;
    INC LR1 1 ; B row ;;
finish:
    {% if s0_n % 2 %}
    {{store(cr.full)}} ;;
    INC LR1 1 ;;
    pad_pair:
    BEQ LR1 LR15 end ;;
    MULT.VE LR0 CR0 0 LR0 {{full}} {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; {{store(cr.full)}} ;;
    INC LR1 1 ; B pad_pair ;;
    end:
    {% else %}
    {{store(cr.packed_tail)}} ;;
    {% endif %}
    HALT ;;
