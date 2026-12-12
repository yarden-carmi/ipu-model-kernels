{% if in0_d0 == 4 and in0_d1 % 64 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR2 1 ;;
stream:
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{cr.in0}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; BLT.S LR1 LR15 stream ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    HALT ;;
{% elif in0_d0 == 1 and in0_d1 > 32 and in0_d1 <= 64 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; DEC LR2 1 ;;
small_group:
    SET LR3 CR0 ; SET LR4 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR4 1 ;;
small_first:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{cr.first_count}} small_first ;;
    SET LR3 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
small_second:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{cr.second_count}} small_second ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 ; INC LR6 1 ;;
    BLT.S LR6 {{cr.groups}} small_group ;;
    HALT ;;
{% else %}
{# Both layouts keep each d2 group contiguous and row-aligned. #}
{% set valid = in0_d0 * in0_d1 %}
{% set full = valid // 128 %}
{% set tail = valid % 128 %}
{% set ir = (in0_d0 * ((in0_d1 + 31) // 32) * 32 + 127) // 128 %}
{% set orows = (in0_d0 * ((in0_d1 + 63) // 64) * 64 + 127) // 128 %}
{% set used = (valid + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; DEC LR2 1 ;;
group:
{% if full %}
    SET LR5 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% if full > 1 %}
copy:
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; INC LR5 1 ; LD.MULT R0 LR1 {{cr.in0}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; BLT.S LR5 LR14 copy ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endif %}
{% if tail %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% if ir > used %}
    ADD LR1 LR1 {{cr.input_skip}} ;;
{% endif %}
{% if orows > used %}
    SET LR5 CR0 ;;
zero:
    MULT.EE LR0 CR0 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; BLT.S LR5 {{cr.output_skip}} zero ;;
{% endif %}
    INC LR6 1 ;;
    BLT.S LR6 {{cr.groups}} group ;;
    HALT ;;
{% endif %}
