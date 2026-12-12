{% set iq = cr.qf_in0 ~ '.L' %}
{% set ds = cr.ds ~ '.L' %}
{% macro segment(count, tag, repeat=false) %}
{{tag}}:
    SET LR3 CR0 ; LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; DEC LR3 1 ;;
{% for group in range((count + 31) // 32) %}
{% for i in range(32 if count - group * 32 >= 32 else count - group * 32) %}
{% set last = group * 32 + i == count - 1 %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ds}} {{iq}} ; ACC.ADD ; INC LR3 1 {% if not last %}; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% elif repeat %}; DEC LR11 1 ; BNE LR11 CR1 {{tag}}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR15 CR0 ;;
    SET LR13 CR0 ;; DEC LR1 1 ; DEC LR5 1 ; INC LR13 128 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    SET LR9 LR7 ; SET LR10 LR8 ; DEC LR4 1 ;;
tile:
    SET LR12 CR0 ; SET LR14 {{cr.lanes}}.L ; DEC LR6 1 ; BNE LR6 CR1 gather_start ;;
    SET LR14 {{cr.lanes}}.H ;;
gather_start:
    DEC LR14 1 ; SUB LR3 LR13 {{cr.res_step}}.H ; LD.MULT R0 LR9 {{cr.in1}} ;;
    MULT.VE LR0 CR0 0 LR0 {{ds}} {{cr.qf_in1}}.L ; ACC.ADD.FIRST ;;
gather:
    MULT.EE LR10 CR1 0 LR0 {{ds}} {{cr.qf_in1}}.L ; AGG.SUM LR12 {{cr.single}}.L ; BEQ LR12 LR14 gather_last ;;
    ADD LR9 LR9 {{cr.res_step}}.L ; ADD LR10 LR10 {{cr.res_step}}.H ; INC LR12 1 ; BLT.S LR10 LR3 no_carry ;;
    DEC LR10 128 ; INC LR9 1 ;;
no_carry:
    LD.MULT R0 LR9 {{cr.in1}} ; B gather ;;
gather_last:
    # Carry the residual cursor into the next channel tile, without loading it yet.
    ADD LR9 LR9 {{cr.res_step}}.L ; ADD LR10 LR10 {{cr.res_step}}.H ; BLT.S LR10 LR3 bias ;;
    DEC LR10 128 ; INC LR9 1 ;;
bias:
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; SET LR2 LR1 ; SET LR11 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD {% if s0_k // 128 %}; INC LR11 {{s0_k // 128}}{% endif %} ;;
{% if s0_k // 128 %}
{{ segment(128, 'full_segment', true) }}
{% endif %}
{% if s0_k % 128 %}
{{ segment(s0_k % 128, 'tail_segment') }}
{% endif %}
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds}}.H {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; SET LR1 LR2 ; INC LR15 1 ;;
    BEQ LR5 {{cr.out_last}} done ;;
{% if in1_d0 > 1 %}
    BEQ LR15 {{cr.in1_d1}} next_batch ;;
{% endif %}
    INC LR8 1 ;;
    BLT.S LR8 LR13 row ;;
    SET LR8 CR0 ; INC LR7 1 ; B row ;;
{% if in1_d0 > 1 %}
next_batch:
    SET LR15 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
{% set skip = (in1_d1 * in1_d2 + 127) // 128 - (in1_d1 - 1) // 128 %}
{% for bit in range(skip.bit_length() - 1, -1, -1) %}
{% if not loop.first %}    ADD LR11 LR11 LR11 ;;{% endif %}
{% if skip // (2 ** bit) % 2 %}    INC LR11 1 ;;{% endif %}
{% endfor %}
    ADD LR7 LR7 LR11 ; B row ;;
{% endif %}
done:
    HALT ;;
