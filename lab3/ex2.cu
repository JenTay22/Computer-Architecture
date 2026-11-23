#include <jetson-utils/videoSource.h>
#include <jetson-utils/videoOutput.h>
#define PIXELS 921600

__global__ void rgb2greyKernel(uchar4* image, int width, int height ){
  int col = blockIdx.x * blockDim.x + threadIdx.x ;
  int row = blockIdx.y * blockDim.y + threadIdx.y;
  if(row < height && col < width){
    int i = row * width + col ;
    float grey = 0.299f*image[i].x + 0.587f*image[i].y + 0.114f*image[i].z ;
    image[i].x = grey ;
    image[i].y  = grey ;
    image[i].z  = grey ;
  }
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
    
    if ( !input->Capture(&image, 1000, &status) ) {
      if (status == videoSource::TIMEOUT)
        continue;
      break; // EOS
    } 
    int height = input->GetHeight();
    int width = input->GetWidth();
    dim3 DimBlock(8, 8) ;
    dim3 DimGrid((width + 7)/8, (height + 7)/8);
    rgb2greyKernel<<<DimGrid, DimBlock>>>(image, width, height);
    if ( output != NULL ) {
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