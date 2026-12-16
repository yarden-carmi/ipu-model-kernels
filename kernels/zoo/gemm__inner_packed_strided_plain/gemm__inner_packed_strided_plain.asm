{# Output channels occupy the lanes. The merge view walks the head planes. #}
{% macro integer(reg, value) %}
    SET {{reg}} CR0 ;;
{% for bit in range(value.bit_length() - 1, -1, -1) %}
{% if not loop.first %}    ADD {{reg}} {{reg}} {{reg}} ;; {% endif %}
{% if (value // 2**bit) % 2 %}    INC {{reg}} 1 ;; {% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
pixel:
    SET LR4 CR0 ; SET LR9 LR14 ;;
    DEC LR4 1 ;;
{% for tile in range((s0_n + 127) // 128) %}
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; SET LR13 LR5 ; SET LR10 LR3 ;;
    SET LR11 LR6 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; SET LR7 CR0 ;;
head_{{tile}}:
    LD.MULT R0 LR13 {{cr.in0}} ; SET LR8 LR11 ;;
    DEC LR8 1 ;;
    SET LR12 CR0 ;;
 kloop_{{tile}}:
    MULT.RC.VE LR0 LR8 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; INC LR8 1 ; INC LR12 1 ; BLT.S LR12 {{cr.kstop}} kloop_{{tile}} ;;
    INC LR11 64 ; INC LR10 1 ;;
    BLT.S LR11 {{cr.slot}} no_pair_wrap_{{tile}} ;;
    SET LR11 CR0 ; INC LR13 1 ;;
no_pair_wrap_{{tile}}:
    BLT.S LR10 {{cr.plane}} no_plane_wrap_{{tile}} ;;
    SET LR10 CR0 ; BEQ LR11 CR0 no_plane_wrap_{{tile}} ;;
    SET LR11 CR0 ; INC LR13 1 ;;
no_plane_wrap_{{tile}}:
    INC LR7 1 ; BLT.S LR7 {{cr.heads}} head_{{tile}} ;;
heads_done_{{tile}}:
{% if loop.last %}
    SET LR5 LR13 ; SET LR6 LR11 ; SET LR3 LR10 ;;
{% endif %}
    SET LR10 LR9 ; SET LR11 LR15 ; SET LR12 CR0 ;;
    DEC LR12 1 ;;
    SET LR13 CR0 ;;
    INC LR13 {{[128, s0_n - tile * 128] | min - 2}} ;;
    LD.MULT R0 LR10 {{cr.in1}} ;;
residual_{{tile}}:
    MULT.EE LR11 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; AGG.SUM LR12 {{cr.pairds}}.L ; INC LR12 1 ; INC LR10 {{s0_m // 128}} ; BEQ LR12 LR13 residual_done_{{tile}} ;;
    INC LR11 {{s0_m % 128}} ;;
    BLT.S LR11 {{cr.slot}} residual_load_{{tile}} ;;
    SUB LR11 LR11 {{cr.slot}} ; INC LR10 1 ;;
residual_load_{{tile}}:
    LD.MULT R0 LR10 {{cr.in1}} ; B residual_{{tile}} ;;
residual_done_{{tile}}:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ;;
{% if not loop.last %}
    ADD LR9 LR9 {{cr.lastm}} ; DEC LR4 1 ;;
    INC LR9 1 ;;
{% endif %}
{% endfor %}
    INC LR1 1 ; BEQ LR1 {{cr.lastm}} done ;;
    INC LR15 1 ;;
    BLT.S LR15 {{cr.slot}} pixel ;;
    SET LR15 CR0 ; INC LR14 1 ; B pixel ;;
done:
{% set used = s0_m * ((s0_n + 127) // 128) %}
{% set total = out0_d0 * ((out0_d1 + 1023) // 1024) * ((out0_d2 * 1024 + 127) // 128) %}
{% if total > used %}
    MULT.VE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    {{integer('LR13', total)}}
pad:
    ACTIVATE.QUANTIZE identity {{cr.pairds}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR2 LR13 pad ;;
{% endif %}
    HALT ;;
