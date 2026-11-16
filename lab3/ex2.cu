#include <jetson-utils/videoSource.h>
#include <jetson-utils/videoOutput.h>

__global__ void rgb2greyKernel(uchar4* image, int width, int height ){
  Gray = 0.299*image->x + 0.587*image->y + 0.114*image->z ;
}

int main( int argc, char** argv ){
  // create input/output streams
  videoSource* input = videoSource::Create(argc, argv, ARG_POSITION(0));
  videoOutput* output = videoOutput::Create(argc, argv, ARG_POSITION(1));
  if ( !input )
  return 0;
  // capture/display loop
  while (true){
    uchar4* image = NULL; // can be uchar3, uchar4, float3, float4
    int status = 0; // see videoSource::Status
    if ( !input->Capture(&image, 1000, &status) ) // 1000ms timeout (default)
    {
    if (status == videoSource::TIMEOUT)
    continue;
    break; // EOS
    }
    if ( output != NULL )
    {
    output->Render(image, input->GetWidth(), input->GetHeight());
    // Update status bar
    char str[256];
    sprintf(str, "Camera Viewer (%ux%u) | %0.1f FPS", input->GetWidth(),
    input->GetHeight(), output->GetFrameRate());
    output->SetStatus(str);
    if (!output->IsStreaming()) // check if the user quit
      break;
    }
  }
}