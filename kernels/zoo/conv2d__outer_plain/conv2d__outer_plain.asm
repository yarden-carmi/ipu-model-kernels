{% set ib = (in0_d1 + 127) // 128 %}
{% macro adjust(reg, amount) %}
{% for i in range(0, amount|abs, 255) %}
    {{ 'INC' if amount > 0 else 'DEC' }} {{reg}} {{ [255, amount|abs - i]|min }} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR12 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR11 CR0 ;;
column:
    SET LR3 CR0 ; SET LR5 LR11 ;;
pixel:
    LD.MULT.CYCLIC LR6 {{cr.weights}} LR12 ;;
    MULT.RC.VE LR12 CR1 0 LR12 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ;;
{% for ky in range(3) %}{% for kx in range(3) %}
{% set tag = ky ~ '_' ~ kx %}
{% if ky == 0 %}    BZ LR3 skip_{{tag}} ;;
{% elif ky == 2 %}    SET LR9 {{cr.height}} ;;
    DEC LR9 1 ;;
    BGE.S LR3 LR9 skip_{{tag}} ;;
{% endif %}
{% if kx == 0 %}    BZ LR2 skip_{{tag}} ;;
{% elif kx == 2 %}    SET LR9 {{cr.width}} ;;
    DEC LR9 1 ;;
    BGE.S LR2 LR9 skip_{{tag}} ;;
{% endif %}
    SET LR7 LR5 ; SET LR8 LR6 ;;
    {{adjust('LR7', ((ky-1)*in0_d3 + kx-1)*ib)}}
    {{adjust('LR8', 1 + (ky*3+kx)*ib)}}
    LD.MULT R0 LR8 {{cr.weights}} ;;
{% for b in range(ib) %}
    LD.MULT.CYCLIC LR7 {{cr.in0}} LR12 ;;
{% if not loop.last %}
    MULT.RC.VV LR12 R0 0 LR12 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.full}}.L ; LD.MULT R0 LR8 {{cr.weights}} ; INC LR7 1 ; INC LR8 1 ;;
{% else %}
    MULT.RC.VV LR12 R0 0 LR12 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.full}}.L ;;
{% endif %}
{% endfor %}
skip_{{tag}}:
{% endfor %}{% endfor %}
    INC LR4 1 ; INC LR3 1 ; ADD LR5 LR5 {{cr.plane}} ;;
    BLT.S LR3 {{cr.height}} pixel ;;
    INC LR2 1 ; ADD LR11 LR11 {{cr.ib}} ;;
    BLT.S LR4 LR15 next_column ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.outds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ; SET LR4 CR0 ;;
next_column:
    BLT.S LR2 {{cr.width}} column ;;
    INC LR0 1 ; ADD LR6 LR6 {{cr.weight_rows}} ;;
    BLT.S LR0 {{cr.cout}} channel ;;
    HALT ;;
